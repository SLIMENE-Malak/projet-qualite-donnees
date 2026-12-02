-- Conformité des codes postaux : exactement 5 chiffres, 75*** à Paris, 91*** à Evry.
WITH codes AS (
    SELECT 'S1' AS source, code_postal, TRIM(code_postal) ~ '^75[0-9]{3}$' AS conforme
    FROM s1.consommation
    UNION ALL
    SELECT 'S2', code_postal, TRIM(code_postal) ~ '^91[0-9]{3}$'
    FROM s2.consommation
)
SELECT source,
    ROUND(100.0 * COUNT(*) FILTER (WHERE conforme) / NULLIF(COUNT(code_postal), 0), 2)
        AS taux_conformite_cp,
    COUNT(*) FILTER (WHERE conforme) AS nb_conformes,
    COUNT(code_postal) AS nb_evalues
FROM codes
GROUP BY source
ORDER BY source;
