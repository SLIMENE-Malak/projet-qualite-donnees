-- Amélioration de la conformité : Code_Postal (S1 Paris ou S2 Evry).
-- Table traitée : {{ params.table }} ; préfixe attendu : {{ params.prefixe }}
--
-- Règle de conformité (la même que l'audit, conformite_cp.sql) : exactement 5 chiffres,
-- commençant par 75 à Paris, 91 à Evry.
--
-- Correction par la forme, pour chaque code non conforme :
--   1. caractères non numériques retirés (espaces, lettres) : 91000a -> 91000 ;
--   2. chiffres en trop retirés, en gardant les 5 premiers : 750050 -> 75005,
--      910000 -> 91000, 9100000 -> 91000.
-- Hypothèse : l'erreur est un ajout en fin de code. La correction n'est appliquée que si
-- le résultat est conforme (5 chiffres, bon préfixe). Sinon (moins de 5 chiffres, autre
-- préfixe), le code passe à NULL : la complétude, qui s'exécute ensuite, le déduit des
-- autres lignes de la même rue.
--
-- Traçabilité : code_postal_origine (valeur avant correction), code_postal_corrige,
-- code_postal_correction (méthode). La colonne code_postal_methode appartient à la
-- complétude et n'est pas touchée.
-- Idempotence : les corrections d'une exécution précédente sont d'abord annulées.
ALTER TABLE {{ params.table }}
    ADD COLUMN IF NOT EXISTS code_postal_origine TEXT,
    ADD COLUMN IF NOT EXISTS code_postal_corrige BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS code_postal_correction TEXT;

-- 1. Annulation des corrections précédentes
UPDATE {{ params.table }}
SET code_postal = code_postal_origine,
    code_postal_origine = NULL,
    code_postal_corrige = FALSE,
    code_postal_correction = NULL
WHERE code_postal_corrige;

-- 2. Correction des codes non conformes
WITH codes_non_conformes AS (
    SELECT id_adr,
        code_postal AS valeur,
        REGEXP_REPLACE(code_postal, '[^0-9]', '', 'g') AS chiffres
    FROM {{ params.table }}
    WHERE NULLIF(TRIM(code_postal), '') IS NOT NULL
        AND code_postal !~ '^{{ params.prefixe }}[0-9]{3}$'
),
corrections AS (
    SELECT id_adr,
        CASE
            WHEN LEFT(chiffres, 5) ~ '^{{ params.prefixe }}[0-9]{3}$' THEN LEFT(chiffres, 5)
        END AS code_corrige,
        CASE
            WHEN LEFT(chiffres, 5) !~ '^{{ params.prefixe }}[0-9]{3}$' THEN 'irreparable_vide'
            ELSE CONCAT_WS(' + ',
                CASE WHEN valeur ~ '[^0-9]' THEN 'caracteres_non_numeriques_retires' END,
                CASE WHEN LENGTH(chiffres) > 5 THEN 'chiffres_en_trop_retires' END
            )
        END AS methode
    FROM codes_non_conformes
)
UPDATE {{ params.table }} c
SET code_postal_origine = c.code_postal,
    code_postal = r.code_corrige,
    code_postal_corrige = TRUE,
    code_postal_correction = r.methode
FROM corrections r
WHERE c.id_adr = r.id_adr;
