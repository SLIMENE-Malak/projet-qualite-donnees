-- Doublons de clé dans IRIS : (id_rue, id_ville) doit identifier une seule ligne.
-- Table mesurée : {{ params.table }} (s4.iris pour l'audit, nettoyage.s4_iris après nettoyage).
-- La rue est comparée en minuscules sans espaces de bord ("BROCA" = "broca").
--   taux_unicite_cle   : clés distinctes / lignes
--   nb_cles_dupliquees : clés portées par plusieurs lignes (ex. BROCA, Paris -> 2 IRIS)
WITH cles AS (
    SELECT LOWER(TRIM(id_rue)) AS rue,
        id_ville,
        COUNT(*) AS nb_lignes
    FROM {{ params.table }}
    GROUP BY LOWER(TRIM(id_rue)), id_ville
),
mesures AS (
    SELECT COUNT(*) AS nb_cles,
        COUNT(*) FILTER (WHERE nb_lignes > 1) AS nb_cles_dupliquees,
        SUM(nb_lignes) AS nb_lignes
    FROM cles
)
INSERT INTO qualite.historique_qualite (facteur, objet, metrique, valeur, unite)
SELECT 'doublons',
    '{{ params.table }} (id_rue, id_ville)',
    v.metrique,
    v.valeur,
    v.unite
FROM mesures m
    CROSS JOIN LATERAL (
        VALUES ('taux_unicite_cle', ROUND(100.0 * m.nb_cles / NULLIF(m.nb_lignes, 0), 2), '%'),
            ('nb_cles_dupliquees', m.nb_cles_dupliquees, 'cles')
    ) AS v(metrique, valeur, unite)
RETURNING objet, metrique, valeur, unite;
