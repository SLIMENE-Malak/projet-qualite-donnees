-- Fin d'une pipeline réussie. En cas d'échec, le statut est posé par commun/metamodele.py.
UPDATE qualite.execution
SET statut = 'succes', date_fin = CURRENT_TIMESTAMP
WHERE id_execution = '{{ dag.dag_id }}__{{ run_id }}';
