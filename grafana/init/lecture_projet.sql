-- Compte en lecture seule de Grafana sur la base du projet (idempotent).
SELECT 'CREATE ROLE grafana_lecture LOGIN'
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'grafana_lecture') \gexec
ALTER ROLE grafana_lecture PASSWORD :'mdp';
ALTER ROLE grafana_lecture SET default_transaction_read_only = on;
-- Les tables sont recréées à chaque exécution : le rôle pg_read_all_data les couvre toutes.
GRANT pg_read_all_data TO grafana_lecture;
