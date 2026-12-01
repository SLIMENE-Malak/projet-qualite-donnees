-- Audit des tables cibles (données calculées), dans qualite.historique_qualite.
-- Schéma mesuré : {{ params.schema }}
--   cible          : cibles calculées à partir des sources (avant nettoyage)
--   cible_nettoyee : cibles calculées à partir des tables nettoyées (après)
-- Le même script mesure les deux : la comparaison avant / après se lit sur l'objet.
--   nb_lignes           : IRIS ou CSP présents dans la cible
--   taux_completude     : valeurs non NULL / lignes, pour chaque colonne calculée
--   taux_couverture_csp : CSP présentes dans la cible / CSP du référentiel s3.csp
WITH mesures (table_cible, colonne, metrique, valeur, unite) AS (
    SELECT 'consommation_iris_paris', '', 'nb_lignes', COUNT(*)::NUMERIC, 'lignes'
    FROM {{ params.schema }}.consommation_iris_paris
    UNION ALL
    SELECT 'consommation_iris_paris', '.conso_moyenne_annuelle', 'taux_completude',
        ROUND(100.0 * COUNT(conso_moyenne_annuelle) / NULLIF(COUNT(*), 0), 2), '%'
    FROM {{ params.schema }}.consommation_iris_paris
    UNION ALL
    SELECT 'consommation_iris_evry', '', 'nb_lignes', COUNT(*)::NUMERIC, 'lignes'
    FROM {{ params.schema }}.consommation_iris_evry
    UNION ALL
    SELECT 'consommation_iris_evry', '.conso_moyenne_annuelle', 'taux_completude',
        ROUND(100.0 * COUNT(conso_moyenne_annuelle) / NULLIF(COUNT(*), 0), 2), '%'
    FROM {{ params.schema }}.consommation_iris_evry
    UNION ALL
    SELECT 'consommation_csp', '', 'nb_lignes', COUNT(*)::NUMERIC, 'lignes'
    FROM {{ params.schema }}.consommation_csp
    UNION ALL
    SELECT 'consommation_csp', '', 'taux_couverture_csp',
        ROUND(100.0 * COUNT(*) / NULLIF((SELECT COUNT(*) FROM s3.csp), 0), 2), '%'
    FROM {{ params.schema }}.consommation_csp
    UNION ALL
    SELECT 'consommation_csp', '.conso_moyenne_annuelle', 'taux_completude',
        ROUND(100.0 * COUNT(conso_moyenne_annuelle) / NULLIF(COUNT(*), 0), 2), '%'
    FROM {{ params.schema }}.consommation_csp
    UNION ALL
    SELECT 'consommation_csp', '.salaire_moyen', 'taux_completude',
        ROUND(100.0 * COUNT(salaire_moyen) / NULLIF(COUNT(*), 0), 2), '%'
    FROM {{ params.schema }}.consommation_csp
)
INSERT INTO qualite.historique_qualite (facteur, objet, metrique, valeur, unite)
SELECT 'completude',
    '{{ params.schema }}.' || table_cible || colonne,
    metrique,
    valeur,
    unite
FROM mesures
WHERE valeur IS NOT NULL
RETURNING objet, metrique, valeur, unite;
