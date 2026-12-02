-- ============================================================
-- Vue intégrée Population x CSP x Consommation sur les tables NETTOYEES
-- ============================================================
-- Même rattachement personne -> logement que audit/coherence_inter_table.sql, mais
-- après la complétude (id_csp traduit, consommations et salaire estimés) et après
-- l'hétérogénéité : Paris est déjà en kW/j, il ne faut PAS rediviser par 1000.
-- unite_ok : FALSE si une ligne de Paris n'a pas été convertie.
WITH personnes AS (
    SELECT 's1' AS source, 'Paris' AS ville, id_personne, nom, prenom, csp, id_csp,
        REGEXP_MATCH(
            TRANSLATE(LOWER(TRIM(adresse)), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc'),
            '(\d+(?:\s?(?:bis|ter))?)\s+([^0-9,]+)$'
        ) AS adr
    FROM nettoyage.s1_population
    UNION ALL
    SELECT 's2', 'Evry', id_personne, nom, prenom, csp, id_csp,
        REGEXP_MATCH(
            TRANSLATE(LOWER(TRIM(adresse)), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc'),
            '(\d+(?:\s?(?:bis|ter))?)\s+([^0-9,]+)$'
        )
    FROM nettoyage.s2_population
),
logements AS (
    SELECT 's1' AS source, LOWER(TRIM(n)) AS n, LOWER(TRIM(nom_rue)) AS rue,
        nb_kw_jour, nb_kw_jour_harmonise AS unite_ok
    FROM nettoyage.s1_consommation
    UNION ALL
    SELECT 's2', LOWER(TRIM(n)), LOWER(TRIM(nom_rue)), nb_kw_jour, TRUE
    FROM nettoyage.s2_consommation
)
SELECT p.ville, p.id_personne, p.nom, p.prenom, p.id_csp,
    COALESCE(s.description, p.csp) AS csp_libelle,
    s.salaire_moyen,
    ROUND(l.nb_kw_jour, 2) AS nb_kw_jour,
    l.unite_ok
FROM personnes p
    JOIN logements l
        ON l.source = p.source
        AND REPLACE(p.adr[1], ' ', '') = l.n
        AND RIGHT(' ' || TRIM(p.adr[2]), LENGTH(l.rue) + 1) = ' ' || l.rue
    LEFT JOIN nettoyage.s3_csp s ON s.id_csp = p.id_csp
ORDER BY p.ville, p.id_personne;
