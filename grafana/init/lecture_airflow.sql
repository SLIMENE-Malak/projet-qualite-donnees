-- Compte en lecture seule de Grafana sur la base interne d'Airflow (idempotent).
-- Accès limité aux colonnes utiles : ni utilisateurs, ni connexions, ni mots de passe.
SELECT 'CREATE ROLE grafana_lecture LOGIN'
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'grafana_lecture') \gexec
ALTER ROLE grafana_lecture PASSWORD :'mdp';
ALTER ROLE grafana_lecture SET default_transaction_read_only = on;
GRANT USAGE ON SCHEMA public TO grafana_lecture;
GRANT SELECT (id, dag_id, run_id, state, start_date, end_date) ON dag_run TO grafana_lecture;
GRANT SELECT (dag_id, run_id, task_id, state, start_date, end_date) ON task_instance TO grafana_lecture;
