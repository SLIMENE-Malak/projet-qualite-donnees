-- Elimination des doublons de personnes (nettoyage.s1_population, nettoyage.s2_population).
-- Les paires viennent de nettoyage.doublons_personne, calculée juste avant par la même
-- règle que l'audit (dags/commun/doublons.py).
--
-- Rien n'est supprimé : chaque fiche reçoit
--   id_personne_unifie : identifiant commun aux deux fiches d'une même personne
--   statut_doublon     : unique | doublon_conserve | doublon_partage | doublon_elimine | doublon_probable
--   poids              : part de la fiche dans les calculs (une personne compte 1 au total)
--   regle_doublon      : règle qui a fixé le poids
--
-- Doublon certain : on garde la fiche la plus exploitable pour Consommation_CSP.
--   R1 : une seule fiche a une adresse -> elle compte 1, l'autre 0
--   R2 : une seule fiche est rattachée à une consommation mesurée (et non imputée)
--        -> elle compte 1, l'autre 0
--   R3 : les deux fiches sont équivalentes (ex. deux logements mesurés) : rien ne
--        permet de choisir, chaque fiche compte 0,5. Aucune mesure n'est perdue.
-- Doublon probable : rien n'est fusionné, les deux fiches comptent 1 et sont signalées.

ALTER TABLE nettoyage.s1_population
    ADD COLUMN IF NOT EXISTS id_personne_unifie TEXT,
    ADD COLUMN IF NOT EXISTS statut_doublon TEXT,
    ADD COLUMN IF NOT EXISTS poids NUMERIC,
    ADD COLUMN IF NOT EXISTS regle_doublon TEXT;

ALTER TABLE nettoyage.s2_population
    ADD COLUMN IF NOT EXISTS id_personne_unifie TEXT,
    ADD COLUMN IF NOT EXISTS statut_doublon TEXT,
    ADD COLUMN IF NOT EXISTS poids NUMERIC,
    ADD COLUMN IF NOT EXISTS regle_doublon TEXT;

-- 1. Etat initial : chaque fiche est une personne unique
UPDATE nettoyage.s1_population
SET id_personne_unifie = 's1:' || id_personne,
    statut_doublon = 'unique',
    poids = 1,
    regle_doublon = NULL;

UPDATE nettoyage.s2_population
SET id_personne_unifie = 's2:' || id_personne,
    statut_doublon = 'unique',
    poids = 1,
    regle_doublon = NULL;

-- 2. Rattachement de chaque fiche à un logement (même jointure que Consommation_CSP) :
--    rang 0 = pas d'adresse, 1 = adresse sans consommation mesurée, 2 = consommation mesurée.
--    "Mesurée" = valeur présente dans la source (une valeur imputée ne compte pas).
--    Numéro et rue : colonnes adresse_numero et adresse_rue, décomposées par le
--    nettoyage de conformité (l'adresse y est réécrite "N rue, CP Ville").
DROP TABLE IF EXISTS rattachement;
CREATE TEMP TABLE rattachement AS
WITH personnes AS (
    SELECT 's1' AS source, id_personne, adresse,
        ARRAY[
            adresse_numero,
            TRANSLATE(LOWER(adresse_rue), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc')
        ] AS adr
    FROM nettoyage.s1_population
    UNION ALL
    SELECT 's2', id_personne, adresse,
        ARRAY[
            adresse_numero,
            TRANSLATE(LOWER(adresse_rue), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc')
        ]
    FROM nettoyage.s2_population
),
logements AS (
    SELECT 's1' AS source, LOWER(TRIM(c.n)) AS n, LOWER(TRIM(c.nom_rue)) AS rue,
        s.nb_kw_jour AS mesure
    FROM nettoyage.s1_consommation c
        JOIN s1.consommation s USING (id_adr)
    UNION ALL
    SELECT 's2', LOWER(TRIM(c.n)), LOWER(TRIM(c.nom_rue)), s.nb_kw_jour
    FROM nettoyage.s2_consommation c
        JOIN s2.consommation s USING (id_adr)
)
SELECT p.source,
    p.id_personne,
    CASE
        WHEN NULLIF(TRIM(p.adresse), '') IS NULL THEN 0
        WHEN BOOL_OR(l.mesure IS NOT NULL) THEN 2
        ELSE 1
    END AS rang
FROM personnes p
    LEFT JOIN logements l
        ON l.source = p.source
        AND REPLACE(p.adr[1], ' ', '') = l.n
        AND RIGHT(' ' || TRIM(p.adr[2]), LENGTH(l.rue) + 1) = ' ' || l.rue
GROUP BY p.source, p.id_personne, p.adresse;

-- 3. Décision pour chaque doublon certain
DROP TABLE IF EXISTS decisions;
CREATE TEMP TABLE decisions AS
SELECT d.source_a, d.id_a, d.source_b, d.id_b,
    d.source_a || ':' || d.id_a AS id_unifie,
    CASE
        WHEN ra.rang > rb.rang THEN 1
        WHEN ra.rang < rb.rang THEN 0
        ELSE 0.5
    END AS poids_a,
    CASE
        WHEN ra.rang <> rb.rang AND LEAST(ra.rang, rb.rang) = 0
            THEN 'R1 : seule fiche avec une adresse'
        WHEN ra.rang <> rb.rang
            THEN 'R2 : seule fiche rattachée à une consommation mesurée'
        ELSE 'R3 : fiches équivalentes, poids partagé'
    END AS regle
FROM nettoyage.doublons_personne d
    JOIN rattachement ra ON ra.source = d.source_a AND ra.id_personne = d.id_a
    JOIN rattachement rb ON rb.source = d.source_b AND rb.id_personne = d.id_b
WHERE d.decision = 'doublon_certain';

-- 4. Application aux deux tables (une fiche peut être côté a ou côté b d'une paire)
UPDATE nettoyage.s1_population p
SET id_personne_unifie = d.id_unifie, poids = d.poids_a, regle_doublon = d.regle
FROM decisions d WHERE d.source_a = 's1' AND d.id_a = p.id_personne;

UPDATE nettoyage.s1_population p
SET id_personne_unifie = d.id_unifie, poids = 1 - d.poids_a, regle_doublon = d.regle
FROM decisions d WHERE d.source_b = 's1' AND d.id_b = p.id_personne;

UPDATE nettoyage.s2_population p
SET id_personne_unifie = d.id_unifie, poids = d.poids_a, regle_doublon = d.regle
FROM decisions d WHERE d.source_a = 's2' AND d.id_a = p.id_personne;

UPDATE nettoyage.s2_population p
SET id_personne_unifie = d.id_unifie, poids = 1 - d.poids_a, regle_doublon = d.regle
FROM decisions d WHERE d.source_b = 's2' AND d.id_b = p.id_personne;

UPDATE nettoyage.s1_population
SET statut_doublon = CASE poids WHEN 1 THEN 'doublon_conserve' WHEN 0 THEN 'doublon_elimine' ELSE 'doublon_partage' END
WHERE regle_doublon IS NOT NULL;

UPDATE nettoyage.s2_population
SET statut_doublon = CASE poids WHEN 1 THEN 'doublon_conserve' WHEN 0 THEN 'doublon_elimine' ELSE 'doublon_partage' END
WHERE regle_doublon IS NOT NULL;

-- 5. Doublons probables : signalés, non fusionnés
UPDATE nettoyage.s1_population p
SET statut_doublon = 'doublon_probable', regle_doublon = 'A vérifier : ' || d.regle
FROM nettoyage.doublons_personne d
WHERE d.decision = 'doublon_probable'
    AND ((d.source_a = 's1' AND d.id_a = p.id_personne) OR (d.source_b = 's1' AND d.id_b = p.id_personne));

UPDATE nettoyage.s2_population p
SET statut_doublon = 'doublon_probable', regle_doublon = 'A vérifier : ' || d.regle
FROM nettoyage.doublons_personne d
WHERE d.decision = 'doublon_probable'
    AND ((d.source_a = 's2' AND d.id_a = p.id_personne) OR (d.source_b = 's2' AND d.id_b = p.id_personne));
