-- Isolation Forest sur les sources : nombre de combinaisons atypiques à vérifier.
-- numérateur / dénominateur : cas atypiques / lignes évaluables. Ce nombre dépend des
-- paramètres du modèle, enregistrés avec la mesure. Le taux de cohérence vient des règles
-- inter-tables (audit/regles_coherence.sql).
{% include 'qualite/_contexte.sql' %}

INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite, parametres)
VALUES ('coherence', 'population.csp x csp.salaire_moyen x consommation.nb_kw_jour', 'nb_cas_atypiques_isolation_forest', 'brut',
    %(nb_anomalies)s, %(nb_anomalies)s, %(nb_evaluables)s, 'cas', %(parametres)s)
{% include 'qualite/_sans_doublon.sql' %};
