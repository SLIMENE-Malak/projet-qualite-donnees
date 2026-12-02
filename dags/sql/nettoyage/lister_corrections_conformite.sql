-- Liste de toutes les valeurs corrigées par le nettoyage de conformité, avant et après,
-- pour vérifier chaque correction (démonstration, compte rendu).
SELECT 'nettoyage.s1_consommation' AS table_nettoyee, id_adr AS identifiant,
    'code_postal' AS colonne, code_postal_origine AS avant, code_postal AS apres,
    code_postal_correction AS methode
FROM nettoyage.s1_consommation WHERE code_postal_corrige
UNION ALL
SELECT 'nettoyage.s2_consommation', id_adr, 'code_postal', code_postal_origine, code_postal,
    code_postal_correction
FROM nettoyage.s2_consommation WHERE code_postal_corrige
UNION ALL
SELECT 'nettoyage.s1_population', id_personne, 'adresse',
    '[' || adresse_origine || ']', '[' || adresse || ']',
    adresse_format || ', code postal : ' || COALESCE(adresse_code_postal_source, 'introuvable')
FROM nettoyage.s1_population WHERE adresse_normalisee
UNION ALL
SELECT 'nettoyage.s2_population', id_personne, 'adresse',
    '[' || adresse_origine || ']', '[' || adresse || ']',
    adresse_format || ', code postal : ' || COALESCE(adresse_code_postal_source, 'introuvable')
FROM nettoyage.s2_population WHERE adresse_normalisee
ORDER BY 1, 3, 2;
