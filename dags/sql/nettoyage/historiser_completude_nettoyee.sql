-- Etape mesurée : {{ params.etape }} ('nettoye' après la complétude, 'final' après tous les nettoyages).
{% include 'qualite/_contexte.sql' %}

-- Historisation de la complétude après nettoyage, dans qualite.historique_qualite.
-- Deux métriques par colonne :
--   * taux_completude : même définition et même objet que l'audit ; l'étape distingue
--     l'avant (brut) de l'après (nettoye, final).
--   * taux_imputation : part des valeurs estimées. Après imputation la complétude
--     atteint mécaniquement 100 % : ce taux dit quelle part est mesurée ou estimée.
-- Les colonnes laissées volontairement à NULL (adresse, CSP non classable) gardent
-- un taux de complétude inférieur à 100 %, sans imputation.
WITH mesures (table_nettoyee, colonne, metrique, numerateur, denominateur) AS (
    -- Population : adresse (jamais imputée), id_csp après traduction (jamais imputé)
    SELECT 'nettoyage.s1_population', v.*, c.nb_lignes
    FROM (
        SELECT COUNT(*) AS nb_lignes,
            COUNT(NULLIF(TRIM(adresse), '')) AS adresse,
            COUNT(id_csp) AS id_csp
        FROM nettoyage.s1_population
    ) c
        CROSS JOIN LATERAL (
            VALUES ('adresse', 'taux_completude', c.adresse),
                ('id_csp', 'taux_completude', c.id_csp)
        ) AS v(colonne, metrique, numerateur)
    UNION ALL
    SELECT 'nettoyage.s2_population', v.*, c.nb_lignes
    FROM (
        SELECT COUNT(*) AS nb_lignes,
            COUNT(NULLIF(TRIM(adresse), '')) AS adresse,
            COUNT(id_csp) AS id_csp
        FROM nettoyage.s2_population
    ) c
        CROSS JOIN LATERAL (
            VALUES ('adresse', 'taux_completude', c.adresse),
                ('id_csp', 'taux_completude', c.id_csp)
        ) AS v(colonne, metrique, numerateur)
    UNION ALL
    -- Consommation : n et nom_rue (détection), code_postal et nb_kw_jour (imputés)
    SELECT 'nettoyage.s1_consommation', v.*, c.nb_lignes
    FROM (
        SELECT COUNT(*) AS nb_lignes,
            COUNT(NULLIF(TRIM(n), '')) AS n,
            COUNT(NULLIF(TRIM(nom_rue), '')) AS nom_rue,
            COUNT(NULLIF(TRIM(code_postal), '')) AS code_postal,
            COUNT(*) FILTER (WHERE code_postal_impute) AS code_postal_impute,
            COUNT(nb_kw_jour) AS nb_kw_jour,
            COUNT(*) FILTER (WHERE nb_kw_jour_impute) AS nb_kw_jour_impute
        FROM nettoyage.s1_consommation
    ) c
        CROSS JOIN LATERAL (
            VALUES ('n', 'taux_completude', c.n),
                ('nom_rue', 'taux_completude', c.nom_rue),
                ('code_postal', 'taux_completude', c.code_postal),
                ('code_postal', 'taux_imputation', c.code_postal_impute),
                ('nb_kw_jour', 'taux_completude', c.nb_kw_jour),
                ('nb_kw_jour', 'taux_imputation', c.nb_kw_jour_impute)
        ) AS v(colonne, metrique, numerateur)
    UNION ALL
    SELECT 'nettoyage.s2_consommation', v.*, c.nb_lignes
    FROM (
        SELECT COUNT(*) AS nb_lignes,
            COUNT(NULLIF(TRIM(n), '')) AS n,
            COUNT(NULLIF(TRIM(nom_rue), '')) AS nom_rue,
            COUNT(NULLIF(TRIM(code_postal), '')) AS code_postal,
            COUNT(*) FILTER (WHERE code_postal_impute) AS code_postal_impute,
            COUNT(nb_kw_jour) AS nb_kw_jour,
            COUNT(*) FILTER (WHERE nb_kw_jour_impute) AS nb_kw_jour_impute
        FROM nettoyage.s2_consommation
    ) c
        CROSS JOIN LATERAL (
            VALUES ('n', 'taux_completude', c.n),
                ('nom_rue', 'taux_completude', c.nom_rue),
                ('code_postal', 'taux_completude', c.code_postal),
                ('code_postal', 'taux_imputation', c.code_postal_impute),
                ('nb_kw_jour', 'taux_completude', c.nb_kw_jour),
                ('nb_kw_jour', 'taux_imputation', c.nb_kw_jour_impute)
        ) AS v(colonne, metrique, numerateur)
    UNION ALL
    -- CSP : salaire_moyen (imputé)
    SELECT 'nettoyage.s3_csp', v.*, c.nb_lignes
    FROM (
        SELECT COUNT(*) AS nb_lignes,
            COUNT(salaire_moyen) AS salaire_moyen,
            COUNT(*) FILTER (WHERE salaire_moyen_impute) AS salaire_moyen_impute
        FROM nettoyage.s3_csp
    ) c
        CROSS JOIN LATERAL (
            VALUES ('salaire_moyen', 'taux_completude', c.salaire_moyen),
                ('salaire_moyen', 'taux_imputation', c.salaire_moyen_impute)
        ) AS v(colonne, metrique, numerateur)
)
INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite)
SELECT 'completude',
    -- même objet que l'audit : nettoyage.s2_consommation -> s2.consommation
    REGEXP_REPLACE(table_nettoyee, '^nettoyage\.(s[0-9])_', '\1.') || '.' || colonne,
    metrique,
    '{{ params.etape }}',
    ROUND(100.0 * numerateur / denominateur, 2),
    numerateur,
    denominateur,
    '%'
FROM mesures
WHERE denominateur > 0
{% include 'qualite/_sans_doublon.sql' %}
RETURNING objet, metrique, etape, valeur, unite;
