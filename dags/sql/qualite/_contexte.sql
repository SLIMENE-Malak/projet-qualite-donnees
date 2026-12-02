-- En-tête commun des scripts d'historisation (inclus par Jinja).
-- Relie les mesures à l'exécution : identifiant transmis par la pipeline, ou propre au
-- DAG s'il est lancé seul (statut 'dag_isole'). Les colonnes id_execution et dag_id de
-- historique_qualite prennent ces valeurs par défaut.
{% set id_execution = (dag_run.conf or {}).get('id_execution') or (dag.dag_id ~ '__' ~ run_id) %}
SELECT set_config('qualite.id_execution', '{{ id_execution }}', false),
    set_config('qualite.dag_id', '{{ dag.dag_id }}', false);

INSERT INTO qualite.execution (id_execution, pipeline, statut)
VALUES ('{{ id_execution }}', '{{ dag.dag_id }}', 'dag_isole')
ON CONFLICT (id_execution) DO NOTHING;
