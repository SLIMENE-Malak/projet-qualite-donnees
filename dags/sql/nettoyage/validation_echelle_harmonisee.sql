-- ============================================================
-- Validation de l'harmonisation d'échelle
-- Comparaison du ratio avant remédiation et après remédiation
-- ============================================================
-- "Après" est mesuré sur nettoyage.s1_consommation, la table réellement utilisée
-- par les cibles nettoyées.
-- Évry sert de référence sans la valeur aberrante (>= 100 kWh/j), traitée par la cohérence.
-- taux_harmonisation = lignes converties / lignes ayant une consommation.

WITH stats_avant AS (
    SELECT
        (SELECT AVG(nb_kw_jour) FROM s1.consommation) AS moyenne_paris_avant,
        (SELECT AVG(nb_kw_jour) FROM s2.consommation WHERE nb_kw_jour < 100) AS moyenne_evry_ref
),
stats_apres AS (
    SELECT
        AVG(nb_kw_jour) AS moyenne_paris_apres,
        COUNT(nb_kw_jour) AS nb_a_convertir,
        COUNT(nb_kw_jour) FILTER (WHERE nb_kw_jour_harmonise) AS nb_converties
    FROM nettoyage.s1_consommation
)
SELECT
    ROUND(s_av.moyenne_paris_avant, 4) AS moyenne_paris_avant,
    ROUND(s_ap.moyenne_paris_apres, 4) AS moyenne_paris_apres,
    ROUND(s_av.moyenne_evry_ref, 4) AS moyenne_evry,
    ROUND(s_av.moyenne_evry_ref / NULLIF(s_av.moyenne_paris_avant, 0), 4) AS ratio_avant,
    ROUND(s_av.moyenne_evry_ref / NULLIF(s_ap.moyenne_paris_apres, 0), 4) AS ratio_apres,
    s_ap.nb_converties AS nb_lignes_converties,
    ROUND(100.0 * s_ap.nb_converties / NULLIF(s_ap.nb_a_convertir, 0), 2) AS taux_harmonisation,
    COALESCE(
        s_av.moyenne_evry_ref / NULLIF(s_ap.moyenne_paris_apres, 0) BETWEEN 0.5 AND 2.0,
        FALSE
    ) AS est_conforme
FROM stats_avant s_av
CROSS JOIN stats_apres s_ap;
