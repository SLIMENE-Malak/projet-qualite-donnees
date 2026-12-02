-- Version des données : nombre de lignes et empreinte du contenu de chaque source. Deux
-- exécutions avec la même empreinte ont travaillé sur exactement les mêmes données.
UPDATE qualite.execution
SET version_sources = (
    SELECT JSONB_OBJECT_AGG(nom, JSONB_BUILD_OBJECT('lignes', lignes, 'empreinte', empreinte))
    FROM (
    SELECT 's1.population' AS nom, COUNT(*) AS lignes, MD5(STRING_AGG(t::TEXT, '|' ORDER BY t::TEXT)) AS empreinte FROM s1.population t
    UNION ALL
    SELECT 's1.consommation' AS nom, COUNT(*) AS lignes, MD5(STRING_AGG(t::TEXT, '|' ORDER BY t::TEXT)) AS empreinte FROM s1.consommation t
    UNION ALL
    SELECT 's2.population' AS nom, COUNT(*) AS lignes, MD5(STRING_AGG(t::TEXT, '|' ORDER BY t::TEXT)) AS empreinte FROM s2.population t
    UNION ALL
    SELECT 's2.consommation' AS nom, COUNT(*) AS lignes, MD5(STRING_AGG(t::TEXT, '|' ORDER BY t::TEXT)) AS empreinte FROM s2.consommation t
    UNION ALL
    SELECT 's3.csp' AS nom, COUNT(*) AS lignes, MD5(STRING_AGG(t::TEXT, '|' ORDER BY t::TEXT)) AS empreinte FROM s3.csp t
    UNION ALL
    SELECT 's4.iris' AS nom, COUNT(*) AS lignes, MD5(STRING_AGG(t::TEXT, '|' ORDER BY t::TEXT)) AS empreinte FROM s4.iris t
    ) v
)
WHERE id_execution = '{{ dag.dag_id }}__{{ run_id }}';
