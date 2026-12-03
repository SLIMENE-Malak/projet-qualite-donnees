-- Début d'une pipeline : tables du métamodèle créées si besoin, puis une ligne dans
-- qualite.execution.
{% include 'qualite/creation_historique_qualite.sql' %}

INSERT INTO qualite.execution (id_execution, pipeline, statut)
VALUES ('{{ dag.dag_id }}__{{ run_id }}', '{{ dag.dag_id }}', 'en_cours')
ON CONFLICT (id_execution) DO UPDATE SET statut = 'en_cours', date_fin = NULL;
