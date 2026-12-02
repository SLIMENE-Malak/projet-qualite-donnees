{% include 'qualite/_contexte.sql' %}

-- Historisation des doublons de personnes après nettoyage.
-- Une personne réelle = un id_personne_unifie ; ses fiches se partagent un poids total de 1.
--   taux_unicite     : personnes distinctes / poids total des fiches comptées (100 % si
--                      plus aucune personne n'est comptée deux fois)
--   taux_redondance  : 100 - taux_unicite
--   nb_doublons_resolus     : paires certaines fusionnées (R1, R2, R3)
--   nb_doublons_probables   : paires signalées, laissées à vérifier
--   nb_personnes_distinctes : personnes réelles après déduplication
WITH fiches AS (
    SELECT id_personne_unifie, poids, statut_doublon FROM nettoyage.s1_population
    UNION ALL
    SELECT id_personne_unifie, poids, statut_doublon FROM nettoyage.s2_population
),
mesures AS (
    SELECT COUNT(DISTINCT id_personne_unifie) AS nb_personnes,
        SUM(poids) AS poids_total,
        (SELECT COUNT(*) FROM nettoyage.doublons_personne WHERE decision = 'doublon_certain') AS nb_resolus,
        (SELECT COUNT(*) FROM nettoyage.doublons_personne WHERE decision = 'doublon_probable') AS nb_probables
    FROM fiches
)
INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite)
SELECT 'doublons', 's1.population <-> s2.population', v.metrique, 'nettoye',
    v.valeur, v.numerateur, v.denominateur, v.unite
FROM mesures m
    CROSS JOIN LATERAL (
        VALUES ('taux_unicite', ROUND(100.0 * m.nb_personnes / NULLIF(m.poids_total, 0), 2),
                m.nb_personnes::NUMERIC, m.poids_total, '%'),
            ('taux_redondance', ROUND(100 - 100.0 * m.nb_personnes / NULLIF(m.poids_total, 0), 2),
                m.poids_total - m.nb_personnes, m.poids_total, '%'),
            ('nb_doublons_resolus', m.nb_resolus, NULL, NULL, 'paires'),
            ('nb_doublons_probables', m.nb_probables, NULL, NULL, 'paires'),
            ('nb_personnes_distinctes', m.nb_personnes, NULL, NULL, 'personnes')
    ) AS v(metrique, valeur, numerateur, denominateur, unite)
{% include 'qualite/_sans_doublon.sql' %}
RETURNING objet, metrique, etape, valeur, unite;
