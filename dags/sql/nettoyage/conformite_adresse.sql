-- Amélioration de la conformité : Adresse (S1 Paris ou S2 Evry).
-- Table traitée : {{ params.table }} ; logements : {{ params.table_consommation }}
--
-- Les deux sources n'ont pas le même format :
--   Paris : "Paris, 20 rue Arthur Groussier"                  (sans code postal)
--   Evry  : "Evry-Courcouronnes, 91000, 19 Boulevard Aguado"
-- Toutes les adresses sont réécrites au format unique "N rue, CP Ville" :
--   "20 rue Arthur Groussier, 75010 Paris"
--   "19 Boulevard Aguado, 91000 Evry-Courcouronnes"
--
-- 1. Espaces normalisés (TRIM, espaces multiples, une espace après chaque virgule).
-- 2. Décomposition : ville, code postal éventuel, numéro (bis/ter compris), rue.
-- 3. Code postal absent de l'adresse (Paris) : repris du logement de même numéro et de
--    même rue dans Consommation (même rattachement que Consommation_CSP), s'il est
--    unique et conforme. Ce script doit donc passer après conformite_cp.sql.
--    Introuvable : "N rue, Ville".
-- 4. Adresse non décomposable : seuls les espaces sont corrigés (adresse_format
--    'non_reconnu'). Adresse manquante : laissée NULL (défaut de complétude).
--
-- Colonnes ajoutées :
--   adresse_origine, adresse_normalisee : valeur avant correction, ligne modifiée ;
--   adresse_numero, adresse_rue, adresse_code_postal, adresse_ville : composants, lus
--     par les rattachements personne -> logement (cibles nettoyées, doublons) ;
--   adresse_code_postal_source : 'adresse' ou 'consommation' ;
--   adresse_format : 'standard' ou 'non_reconnu'.
-- Idempotence : les corrections d'une exécution précédente sont d'abord annulées.
ALTER TABLE {{ params.table }}
    ADD COLUMN IF NOT EXISTS adresse_origine TEXT,
    ADD COLUMN IF NOT EXISTS adresse_normalisee BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS adresse_numero TEXT,
    ADD COLUMN IF NOT EXISTS adresse_rue TEXT,
    ADD COLUMN IF NOT EXISTS adresse_code_postal TEXT,
    ADD COLUMN IF NOT EXISTS adresse_ville TEXT,
    ADD COLUMN IF NOT EXISTS adresse_code_postal_source TEXT,
    ADD COLUMN IF NOT EXISTS adresse_format TEXT;

-- 1. Annulation des corrections précédentes
UPDATE {{ params.table }}
SET adresse = adresse_origine,
    adresse_origine = NULL,
    adresse_normalisee = FALSE
WHERE adresse_normalisee;

UPDATE {{ params.table }}
SET adresse_numero = NULL,
    adresse_rue = NULL,
    adresse_code_postal = NULL,
    adresse_ville = NULL,
    adresse_code_postal_source = NULL,
    adresse_format = NULL;

-- 2. Normalisation, décomposition, code postal, réécriture
WITH espaces AS (
    SELECT id_personne,
        adresse AS avant,
        NULLIF(
            REGEXP_REPLACE(
                REGEXP_REPLACE(TRIM(adresse), '\s+', ' ', 'g'),
                '\s*,\s*', ', ', 'g'
            ),
            ''
        ) AS texte
    FROM {{ params.table }}
    WHERE adresse IS NOT NULL
),
decomposition AS (
    SELECT id_personne, avant, texte,
        REGEXP_MATCH(texte, '^([^,]+), (?:([0-9]{5}), )?([0-9]+(?: ?(?:bis|ter))?) (.+)$', 'i') AS m
    FROM espaces
),
composants AS (
    SELECT id_personne, avant, texte,
        TRIM(m[1]) AS ville,
        m[2] AS cp_adresse,
        LOWER(REPLACE(m[3], ' ', '')) AS numero,
        TRIM(m[4]) AS rue
    FROM decomposition
),
cp_logement AS (
    SELECT a.id_personne,
        MIN(TRIM(c.code_postal)) AS code_postal
    FROM composants a
        JOIN {{ params.table_consommation }} c
            ON LOWER(TRIM(c.n)) = a.numero
            AND RIGHT(
                ' ' || TRANSLATE(LOWER(a.rue), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc'),
                LENGTH(LOWER(TRIM(c.nom_rue))) + 1
            ) = ' ' || LOWER(TRIM(c.nom_rue))
    WHERE a.rue IS NOT NULL
        AND TRIM(c.code_postal) ~ '^[0-9]{5}$'
    GROUP BY a.id_personne
    HAVING COUNT(DISTINCT TRIM(c.code_postal)) = 1
),
resultat AS (
    SELECT a.id_personne, a.avant, a.ville, a.numero, a.rue,
        COALESCE(a.cp_adresse, l.code_postal) AS code_postal,
        CASE
            WHEN a.cp_adresse IS NOT NULL THEN 'adresse'
            WHEN l.code_postal IS NOT NULL THEN 'consommation'
        END AS cp_source,
        CASE
            WHEN a.rue IS NULL THEN a.texte
            ELSE a.numero || ' ' || a.rue || ', '
                || CONCAT_WS(' ', COALESCE(a.cp_adresse, l.code_postal), a.ville)
        END AS apres
    FROM composants a
        LEFT JOIN cp_logement l ON l.id_personne = a.id_personne
)
UPDATE {{ params.table }} p
SET adresse_origine = CASE WHEN r.apres IS DISTINCT FROM r.avant THEN r.avant END,
    adresse_normalisee = r.apres IS DISTINCT FROM r.avant,
    adresse = r.apres,
    adresse_numero = r.numero,
    adresse_rue = r.rue,
    adresse_code_postal = r.code_postal,
    adresse_ville = r.ville,
    adresse_code_postal_source = r.cp_source,
    adresse_format = CASE WHEN r.rue IS NULL THEN 'non_reconnu' ELSE 'standard' END
FROM resultat r
WHERE p.id_personne = r.id_personne;
