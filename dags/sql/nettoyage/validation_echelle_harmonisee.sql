-- ============================================================
-- Validation de l'harmonisation d'échelle
-- Comparaison du ratio avant remédiation et après remédiation
-- ============================================================

WITH stats_avant AS (
    SELECT
        (SELECT AVG(nb_kw_jour) FROM s1.consommation) AS moyenne_paris_avant,
        (SELECT AVG(nb_kw_jour) FROM s2.consommation WHERE nb_kw_jour < 100) AS moyenne_evry_ref,
        (SELECT COUNT(*) FROM s1.consommation) AS nb_lignes
),
stats_apres AS (
    SELECT
        (SELECT AVG(nb_kw_jour_harmonise) FROM nettoyage.consommation_paris_harmonisee) AS moyenne_paris_apres
)
SELECT
    ROUND(s_av.moyenne_paris_avant, 4) AS moyenne_paris_avant,
    ROUND(s_ap.moyenne_paris_apres, 4) AS moyenne_paris_apres,
    ROUND(s_av.moyenne_evry_ref, 4) AS moyenne_evry,
    ROUND(s_av.moyenne_evry_ref / NULLIF(s_av.moyenne_paris_avant, 0), 4) AS ratio_avant,
    ROUND(s_av.moyenne_evry_ref / NULLIF(s_ap.moyenne_paris_apres, 0), 4) AS ratio_apres,
    s_av.nb_lignes AS nb_lignes_converties,
    CASE
        WHEN (s_av.moyenne_evry_ref / NULLIF(s_ap.moyenne_paris_apres, 0)) BETWEEN 0.5 AND 2.0
            THEN 'CONFORME : Unités harmonisées (ratio ≈ 1)'
        ELSE 'NON CONFORME : Écart résiduel'
    END AS statut_validation
FROM stats_avant s_av
CROSS JOIN stats_apres s_ap;

