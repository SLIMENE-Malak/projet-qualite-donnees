-- Hétérogénéité après conversion de Paris en kW (valeurs de valider_harmonisation_echelle).
-- Le ratio hors valeurs aberrantes est mesuré avant et après, avec la même formule.
{% include 'qualite/_contexte.sql' %}

INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite, parametres)
VALUES
    ('heterogeneite', 's1.consommation.nb_kw_jour <-> s2.consommation.nb_kw_jour', 'ratio_echelle_hors_aberrantes', 'brut',
        %(ratio_avant)s, %(moyenne_evry)s, %(moyenne_paris_avant)s, 'ratio', '{"seuil_aberrant": 100}'),
    ('heterogeneite', 's1.consommation.nb_kw_jour <-> s2.consommation.nb_kw_jour', 'ratio_echelle_hors_aberrantes', 'nettoye',
        %(ratio_apres)s, %(moyenne_evry)s, %(moyenne_paris_apres)s, 'ratio', '{"seuil_aberrant": 100}'),
    ('heterogeneite', 's1.consommation.nb_kw_jour', 'taux_harmonisation_echelle', 'nettoye',
        %(taux_harmonisation)s, %(nb_lignes_converties)s,
        (SELECT COUNT(nb_kw_jour) FROM nettoyage.s1_consommation), '%%', '{"facteur_conversion": 0.001}'),
    ('heterogeneite', 's1.consommation.nb_kw_jour', 'nb_lignes_harmonisees', 'nettoye',
        %(nb_lignes_converties)s, NULL, NULL, 'lignes', NULL)
{% include 'qualite/_sans_doublon.sql' %};
