-- Historisation de l'audit des doublons de personnes (Paris <-> Evry et intra-ville).
-- Valeurs calculées par la tâche detecter_doublons_personnes (dags/commun/doublons.py).
-- Les seuils utilisés sont enregistrés dans la colonne parametres.
{% include 'qualite/_contexte.sql' %}

INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite, parametres)
VALUES
    ('doublons', 's1.population <-> s2.population', 'taux_redondance', 'brut', %(taux_redondance)s,
        %(nb_doublons_certains)s + %(nb_doublons_probables)s, %(nb_enregistrements)s, '%%', %(parametres)s),
    ('doublons', 's1.population <-> s2.population', 'taux_unicite', 'brut', %(taux_unicite)s,
        %(nb_enregistrements)s - (%(nb_doublons_certains)s + %(nb_doublons_probables)s), %(nb_enregistrements)s, '%%', %(parametres)s),
    ('doublons', 's1.population <-> s2.population', 'nb_doublons_certains', 'brut', %(nb_doublons_certains)s,
        NULL, NULL, 'paires', %(parametres)s),
    ('doublons', 's1.population <-> s2.population', 'nb_doublons_probables', 'brut', %(nb_doublons_probables)s,
        NULL, NULL, 'paires', %(parametres)s)
{% include 'qualite/_sans_doublon.sql' %};
