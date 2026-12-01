-- Amélioration de la complétude : Consommation (S1 Paris ou S2 Evry).
-- Table traitée : {{ params.table }}
-- Chaque ville est traitée séparément : chaque source garde sa propre unité, ce
-- nettoyage ne dépend donc pas de celui de l'hétérogénéité.
--
-- N, Nom_Rue : détection seulement. Aucune source ne permet de les reconstruire
-- (Population est justement rattachée à Consommation par le numéro et la rue).
--
-- Code_Postal : déduit des autres lignes de la même rue, si elles ont toutes le même
-- code postal. Sinon NULL. Pas de constante par ville : 75000 n'est pas un code postal
-- parisien et Evry-Courcouronnes en a deux (91000, 91080). Les codes invalides sont
-- traités par le nettoyage de conformité, qui s'exécute avant : seuls les codes qu'il
-- a laissés vides sont complétés ici.
--
-- NB_KW_Jour : médiane des consommations mesurées de la même rue, sinon de toute la
-- ville. La médiane résiste à la valeur aberrante d'Evry (548,49).
--
-- Traçabilité : <colonne>_impute (valeur estimée ou mesurée) et <colonne>_methode.
-- Idempotence : les imputations d'une exécution précédente sont d'abord annulées, et
-- seules les valeurs mesurées servent au calcul.
ALTER TABLE {{ params.table }}
    ADD COLUMN IF NOT EXISTS code_postal_impute BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS code_postal_methode TEXT,
    ADD COLUMN IF NOT EXISTS nb_kw_jour_impute BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS nb_kw_jour_methode TEXT;

-- 1. Annulation des imputations précédentes
UPDATE {{ params.table }}
SET code_postal = NULL,
    code_postal_impute = FALSE,
    code_postal_methode = NULL
WHERE code_postal_impute;

UPDATE {{ params.table }}
SET nb_kw_jour = NULL,
    nb_kw_jour_impute = FALSE,
    nb_kw_jour_methode = NULL
WHERE nb_kw_jour_impute;

-- 2. Code postal : même rue, code postal unique
WITH cp_par_rue AS (
    SELECT LOWER(TRIM(nom_rue)) AS rue,
        MIN(TRIM(code_postal)) AS code_postal
    FROM {{ params.table }}
    WHERE NULLIF(TRIM(code_postal), '') IS NOT NULL
        AND NULLIF(TRIM(nom_rue), '') IS NOT NULL
    GROUP BY LOWER(TRIM(nom_rue))
    HAVING COUNT(DISTINCT TRIM(code_postal)) = 1
)
UPDATE {{ params.table }} c
SET code_postal = r.code_postal,
    code_postal_impute = TRUE,
    code_postal_methode = 'meme_rue'
FROM cp_par_rue r
WHERE NULLIF(TRIM(c.code_postal), '') IS NULL
    AND LOWER(TRIM(c.nom_rue)) = r.rue;

-- 3. NB_KW_Jour : médiane de la rue, sinon médiane de la ville
WITH mesures AS (
    SELECT NULLIF(LOWER(TRIM(nom_rue)), '') AS rue,
        nb_kw_jour
    FROM {{ params.table }}
    WHERE nb_kw_jour IS NOT NULL
),
mediane_rue AS (
    SELECT rue,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY nb_kw_jour) AS mediane
    FROM mesures
    WHERE rue IS NOT NULL
    GROUP BY rue
),
mediane_ville AS (
    SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY nb_kw_jour) AS mediane
    FROM mesures
),
imputations AS (
    SELECT c.id_adr,
        COALESCE(r.mediane, v.mediane)::NUMERIC AS valeur,
        CASE
            WHEN r.mediane IS NOT NULL THEN 'mediane_rue'
            ELSE 'mediane_ville'
        END AS methode
    FROM {{ params.table }} c
        CROSS JOIN mediane_ville v
        LEFT JOIN mediane_rue r ON r.rue = LOWER(TRIM(c.nom_rue))
    WHERE c.nb_kw_jour IS NULL
        AND COALESCE(r.mediane, v.mediane) IS NOT NULL
)
UPDATE {{ params.table }} c
SET nb_kw_jour = i.valeur,
    nb_kw_jour_impute = TRUE,
    nb_kw_jour_methode = i.methode
FROM imputations i
WHERE c.id_adr = i.id_adr;
