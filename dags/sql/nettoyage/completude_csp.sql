-- Amélioration de la complétude : CSP (S3), table nettoyage.s3_csp.
--
-- Salaire_Moyen : estimé à partir des bornes, corrigé par un ratio observé.
--   1. Salaire_Min et Salaire_Max sont convertis en nombres ("16 800" -> 16800).
--   2. Le milieu (Min + Max) / 2 surestime le salaire moyen des CSP renseignées :
--      le rapport salaire moyen / milieu vaut 0,87 à 0,94 (médiane ≈ 0,909).
--   3. Salaire moyen manquant = milieu × ratio médian, arrondi à l'euro.
--      CSP 6 : 26 445 × 0,909 ≈ 24 039.
-- La valeur est marquée comme estimée (salaire_moyen_impute) ; la méthode garde le
-- ratio utilisé. Seules les valeurs mesurées servent au calcul du ratio.
ALTER TABLE nettoyage.s3_csp
    ADD COLUMN IF NOT EXISTS salaire_min_num NUMERIC,
    ADD COLUMN IF NOT EXISTS salaire_max_num NUMERIC,
    ADD COLUMN IF NOT EXISTS salaire_moyen_impute BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS salaire_moyen_methode TEXT;

-- 1. Annulation des imputations précédentes
UPDATE nettoyage.s3_csp
SET salaire_moyen = NULL,
    salaire_moyen_impute = FALSE,
    salaire_moyen_methode = NULL
WHERE salaire_moyen_impute;

-- 2. Bornes en nombres : on retire tout ce qui n'est pas un chiffre (espaces des milliers)
UPDATE nettoyage.s3_csp
SET salaire_min_num = NULLIF(REGEXP_REPLACE(salaire_min, '[^0-9]', '', 'g'), '')::NUMERIC,
    salaire_max_num = NULLIF(REGEXP_REPLACE(salaire_max, '[^0-9]', '', 'g'), '')::NUMERIC;

-- 3. Estimation : milieu des bornes × ratio médian observé
WITH ratio AS (
    SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (
            ORDER BY salaire_moyen / ((salaire_min_num + salaire_max_num) / 2)
        )::NUMERIC AS ratio_median
    FROM nettoyage.s3_csp
    WHERE salaire_moyen IS NOT NULL
        AND salaire_min_num IS NOT NULL
        AND salaire_max_num IS NOT NULL
)
UPDATE nettoyage.s3_csp c
SET salaire_moyen = ROUND((c.salaire_min_num + c.salaire_max_num) / 2 * r.ratio_median, 0),
    salaire_moyen_impute = TRUE,
    salaire_moyen_methode = 'milieu_bornes_x_ratio_median ('
        || ROUND(r.ratio_median, 4) || ')'
FROM ratio r
WHERE c.salaire_moyen IS NULL
    AND c.salaire_min_num IS NOT NULL
    AND c.salaire_max_num IS NOT NULL
    AND r.ratio_median IS NOT NULL;
