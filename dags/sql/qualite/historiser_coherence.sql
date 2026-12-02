-- ============================================================
-- Insertion des métriques d'audit de cohérence inter-table
-- dans qualite.historique_qualite
-- ============================================================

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
        'coherence',
        'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
        'taux_coherence',
        %(taux_coherence)s,
        '%%'
    ),
    (
        'coherence',
        'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
        'taux_anomalies',
        %(taux_anomalies)s,
        '%%'
    ),
    (
        'coherence',
        'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
        'nb_anomalies',
        %(nb_anomalies)s,
        'anomalies'
    );

