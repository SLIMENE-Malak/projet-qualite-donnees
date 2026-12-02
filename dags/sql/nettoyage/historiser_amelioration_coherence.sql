-- ============================================================
-- Insertion des indicateurs d'amélioration de la qualité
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
        'nb_anomalies_detectees',
        %(nb_anomalies_detectees)s,
        'anomalies'
    ),
    (
        'coherence',
        'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
        'nb_hors_champ',
        %(nb_hors_champ)s,
        'anomalies'
    ),
    (
        'coherence',
        'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
        'nb_mises_en_quarantaine',
        %(nb_mises_en_quarantaine)s,
        'anomalies'
    ),
    (
        'coherence',
        'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
        'nb_en_attente_revue',
        %(nb_en_attente_revue)s,
        'anomalies'
    );

