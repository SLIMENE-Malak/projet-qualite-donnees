-- ============================================================
-- Harmonisation d'échelle de s1.consommation (Paris)
-- Conversion des Watts/jour vers kW/jour par multiplication par 10^-3
-- ============================================================

TRUNCATE TABLE nettoyage.consommation_paris_harmonisee;

INSERT INTO nettoyage.consommation_paris_harmonisee (
    id_adr,
    n,
    nom_rue,
    code_postal,
    nb_w_jour_initial,
    nb_kw_jour_harmonise,
    unite_initiale,
    unite_harmonisee,
    facteur_conversion
)
SELECT
    id_adr,
    n,
    nom_rue,
    code_postal,
    nb_kw_jour AS nb_w_jour_initial,
    ROUND((nb_kw_jour * 0.001), 4) AS nb_kw_jour_harmonise,
    'W/j' AS unite_initiale,
    'kW/j' AS unite_harmonisee,
    0.001 AS facteur_conversion
FROM s1.consommation;

