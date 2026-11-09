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
        'taux_coherence_avant_remediation',
        %(taux_coherence_avant)s,
        '%%'
    ),
    (
        'coherence',
        'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
        'taux_coherence_apres_remediation',
        %(taux_coherence_apres)s,
        '%%'
    ),
    (
        'coherence',
        'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
        'taux_correction',
        %(taux_correction)s,
        '%%'
    ),
    (
        'coherence',
        'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
        'taux_resolution_globale',
        %(taux_resolution_globale)s,
        '%%'
    ),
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
        'nb_anomalies_corrigees',
        %(nb_anomalies_corrigees)s,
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

