-- ============================================================
-- Requête d'audit : Cohérence inter-table
-- Jointure entre s1/s2.population, s3.csp et s1/s2.consommation
-- ============================================================

WITH pop_paris AS (
    SELECT
        p.id_personne,
        p.nom,
        p.prenom,
        p.adresse,
        p.csp AS csp_libelle,
        m.id_csp,
        regexp_match(
            translate(lower(trim(p.adresse)), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc'),
            '(\d+(?:\s?(?:bis|ter))?)\s+([^0-9,]+)$'
        ) AS adr
    FROM s1.population p
    LEFT JOIN s3.correspondance_csp m ON m.libelle_source = p.csp
),
conso_paris AS (
    SELECT
        lower(trim(n)) AS n,
        lower(trim(nom_rue)) AS rue,
        nb_kw_jour
    FROM s1.consommation
),
paris AS (
    SELECT
        'Paris' AS ville,
        p.id_personne,
        p.nom,
        p.prenom,
        p.adresse,
        p.id_csp,
        p.csp_libelle,
        s.salaire_moyen,
        -- Harmonisation d'échelle (Watts/j -> kWh/j)
        ROUND(c.nb_kw_jour / 1000.0, 2) AS nb_kw_jour,
        c.nb_kw_jour AS nb_kw_jour_brut
    FROM pop_paris p
    JOIN conso_paris c
        ON replace(p.adr[1], ' ', '') = c.n
        AND right(' ' || trim(p.adr[2]), length(c.rue) + 1) = ' ' || c.rue
    LEFT JOIN s3.csp s ON s.id_csp = p.id_csp
),
pop_evry AS (
    SELECT
        p.id_personne,
        p.nom,
        p.prenom,
        p.adresse,
        p.csp AS id_csp,
        regexp_match(
            translate(lower(trim(p.adresse)), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc'),
            '(\d+(?:\s?(?:bis|ter))?)\s+([^0-9,]+)$'
        ) AS adr
    FROM s2.population p
),
conso_evry AS (
    SELECT
        lower(trim(n)) AS n,
        lower(trim(nom_rue)) AS rue,
        nb_kw_jour
    FROM s2.consommation
),
evry AS (
    SELECT
        'Evry' AS ville,
        p.id_personne,
        p.nom,
        p.prenom,
        p.adresse,
        p.id_csp,
        s.description AS csp_libelle,
        s.salaire_moyen,
        ROUND(c.nb_kw_jour, 2) AS nb_kw_jour,
        c.nb_kw_jour AS nb_kw_jour_brut
    FROM pop_evry p
    JOIN conso_evry c
        ON replace(p.adr[1], ' ', '') = c.n
        AND right(' ' || trim(p.adr[2]), length(c.rue) + 1) = ' ' || c.rue
    LEFT JOIN s3.csp s ON s.id_csp = p.id_csp
)
SELECT * FROM paris
UNION ALL
SELECT * FROM evry
ORDER BY ville, id_personne;

