-- Nettoyage de la cohérence : cas suivis, et Isolation Forest après quarantaine (même
-- compteur que l'audit). Les paramètres et seuils sont enregistrés avec chaque mesure.
{% include 'qualite/_contexte.sql' %}

INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite, parametres)
VALUES
    ('coherence', 'population.csp x csp.salaire_moyen x consommation.nb_kw_jour', 'nb_anomalies_detectees', 'nettoye', %(nb_anomalies_detectees)s, NULL, NULL, 'anomalies', %(parametres)s),
    ('coherence', 'population.csp x csp.salaire_moyen x consommation.nb_kw_jour', 'nb_hors_champ', 'nettoye', %(nb_hors_champ)s, NULL, NULL, 'anomalies', %(parametres)s),
    ('coherence', 'population.csp x csp.salaire_moyen x consommation.nb_kw_jour', 'nb_mises_en_quarantaine', 'nettoye', %(nb_mises_en_quarantaine)s, NULL, NULL, 'anomalies', %(parametres)s),
    ('coherence', 'population.csp x csp.salaire_moyen x consommation.nb_kw_jour', 'nb_en_attente_revue', 'nettoye', %(nb_en_attente_revue)s, NULL, NULL, 'anomalies', %(parametres)s),
    ('coherence', 'population.csp x csp.salaire_moyen x consommation.nb_kw_jour', 'nb_cas_atypiques_isolation_forest', 'nettoye',
        %(nb_atypiques)s, %(nb_atypiques)s, %(nb_evaluables)s, 'cas', %(parametres)s)
{% include 'qualite/_sans_doublon.sql' %};
