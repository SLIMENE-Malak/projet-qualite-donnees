-- Isolation Forest : nombre de combinaisons atypiques a verifier.
-- Pas de pourcentage : il dependrait du reglage contamination. Le taux officiel
-- de coherence vient des regles (audit/regles_coherence.sql).
INSERT INTO qualite.historique_qualite (facteur, objet, metrique, valeur, unite)
VALUES (
    'coherence',
    'population.csp x csp.salaire_moyen x consommation.nb_kw_jour',
    'nb_cas_atypiques_isolation_forest',
    %(nb_anomalies)s,
    'cas'
);
