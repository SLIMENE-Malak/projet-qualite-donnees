-- Historisation de l'audit des doublons de personnes (Paris <-> Evry et intra-ville).
-- Valeurs calculées par la tâche detecter_doublons_personnes (dags/commun/doublons.py).
INSERT INTO qualite.historique_qualite
    (
        facteur,
        objet,
        metrique,
        valeur,
        unite
    )
VALUES
    (
        'doublons',
        's1.population <-> s2.population',
        'taux_redondance',
        %(taux_redondance)s,
        '%%'
    ),
    (
        'doublons',
        's1.population <-> s2.population',
        'taux_unicite',
        %(taux_unicite)s,
        '%%'
    ),
    (
        'doublons',
        's1.population <-> s2.population',
        'nb_doublons_certains',
        %(nb_doublons_certains)s,
        'paires'
    ),
    (
        'doublons',
        's1.population <-> s2.population',
        'nb_doublons_probables',
        %(nb_doublons_probables)s,
        'paires'
    );
