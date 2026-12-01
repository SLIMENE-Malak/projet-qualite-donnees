-- Liste de toutes les valeurs ajoutées ou signalées par le nettoyage de complétude,
-- pour vérifier chaque correction (démonstration, compte rendu).
SELECT 'nettoyage.s1_consommation' AS table_nettoyee, id_adr AS identifiant,
    'nb_kw_jour' AS colonne, nb_kw_jour::TEXT AS valeur, nb_kw_jour_methode AS methode
FROM nettoyage.s1_consommation WHERE nb_kw_jour_impute
UNION ALL
SELECT 'nettoyage.s2_consommation', id_adr, 'nb_kw_jour', nb_kw_jour::TEXT, nb_kw_jour_methode
FROM nettoyage.s2_consommation WHERE nb_kw_jour_impute
UNION ALL
SELECT 'nettoyage.s1_consommation', id_adr, 'code_postal', code_postal, code_postal_methode
FROM nettoyage.s1_consommation WHERE code_postal_impute
UNION ALL
SELECT 'nettoyage.s2_consommation', id_adr, 'code_postal', code_postal, code_postal_methode
FROM nettoyage.s2_consommation WHERE code_postal_impute
UNION ALL
SELECT 'nettoyage.s3_csp', id_csp, 'salaire_moyen', salaire_moyen::TEXT, salaire_moyen_methode
FROM nettoyage.s3_csp WHERE salaire_moyen_impute
UNION ALL
SELECT 'nettoyage.s1_population', id_personne, 'adresse', NULL, 'statut : ' || statut_adresse
FROM nettoyage.s1_population WHERE statut_adresse <> 'renseignee'
UNION ALL
SELECT 'nettoyage.s2_population', id_personne, 'adresse', NULL, 'statut : ' || statut_adresse
FROM nettoyage.s2_population WHERE statut_adresse <> 'renseignee'
UNION ALL
SELECT 'nettoyage.s1_population', id_personne, 'id_csp', csp, 'statut : ' || statut_csp
FROM nettoyage.s1_population WHERE statut_csp <> 'classee'
UNION ALL
SELECT 'nettoyage.s2_population', id_personne, 'id_csp', csp, 'statut : ' || statut_csp
FROM nettoyage.s2_population WHERE statut_csp <> 'classee'
ORDER BY 1, 3, 2;
