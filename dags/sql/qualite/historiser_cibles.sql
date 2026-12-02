-- Audit des tables cibles (données calculées), dans qualite.historique_qualite.
-- Schéma mesuré : {{ params.schema }}
--   cible          : cibles calculées à partir des sources (étape 'brut')
--   cible_nettoyee : cibles calculées à partir des tables nettoyées (étape 'final')
-- Le même script mesure les deux, sous le même objet : l'étape distingue avant et après.
{% include 'qualite/_contexte.sql' %}

WITH mesures (objet, metrique, numerateur, denominateur) AS (
    SELECT 'consommation_csp', 'taux_couverture_csp', COUNT(*), (SELECT COUNT(*) FROM s3.csp)
    FROM {{ params.schema }}.consommation_csp
    UNION ALL
    SELECT 'consommation_iris_paris', 'nb_lignes', COUNT(*), NULL
    FROM {{ params.schema }}.consommation_iris_paris
    UNION ALL
    SELECT 'consommation_iris_paris.conso_moyenne_annuelle', 'taux_completude', COUNT(conso_moyenne_annuelle), COUNT(*)
    FROM {{ params.schema }}.consommation_iris_paris
    UNION ALL
    SELECT 'consommation_iris_evry', 'nb_lignes', COUNT(*), NULL
    FROM {{ params.schema }}.consommation_iris_evry
    UNION ALL
    SELECT 'consommation_iris_evry.conso_moyenne_annuelle', 'taux_completude', COUNT(conso_moyenne_annuelle), COUNT(*)
    FROM {{ params.schema }}.consommation_iris_evry
    UNION ALL
    SELECT 'consommation_csp', 'nb_lignes', COUNT(*), NULL
    FROM {{ params.schema }}.consommation_csp
    UNION ALL
    SELECT 'consommation_csp.conso_moyenne_annuelle', 'taux_completude', COUNT(conso_moyenne_annuelle), COUNT(*)
    FROM {{ params.schema }}.consommation_csp
    UNION ALL
    SELECT 'consommation_csp.salaire_moyen', 'taux_completude', COUNT(salaire_moyen), COUNT(*)
    FROM {{ params.schema }}.consommation_csp
)
INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite)
SELECT d.facteur, 'cible.' || m.objet, m.metrique,
    '{% if params.schema == "cible" %}brut{% else %}final{% endif %}',
    CASE WHEN d.unite = '%' THEN ROUND(100.0 * m.numerateur / NULLIF(m.denominateur, 0), 2)
        ELSE m.numerateur END,
    CASE WHEN d.unite = '%' THEN m.numerateur END,
    m.denominateur,
    d.unite
FROM mesures m
    JOIN qualite.metrique d ON d.metrique = m.metrique
{% include 'qualite/_sans_doublon.sql' %}
RETURNING objet, metrique, etape, valeur, unite;
