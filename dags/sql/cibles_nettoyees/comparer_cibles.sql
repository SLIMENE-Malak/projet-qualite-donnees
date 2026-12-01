-- Comparaison avant / après des tables cibles (vérification, démonstration).
-- avant = cible.* (calculé sur les sources), apres = cible_nettoyee.* (sur les tables nettoyées).
SELECT 'consommation_iris_paris' AS table_cible,
    COALESCE(a.id_iris, n.id_iris) AS identifiant,
    'conso_moyenne_annuelle' AS colonne,
    ROUND(a.conso_moyenne_annuelle, 2) AS avant,
    ROUND(n.conso_moyenne_annuelle, 2) AS apres
FROM cible.consommation_iris_paris a
    FULL JOIN cible_nettoyee.consommation_iris_paris n ON n.id_iris = a.id_iris
UNION ALL
SELECT 'consommation_iris_evry',
    COALESCE(a.id_iris, n.id_iris),
    'conso_moyenne_annuelle',
    ROUND(a.conso_moyenne_annuelle, 2),
    ROUND(n.conso_moyenne_annuelle, 2)
FROM cible.consommation_iris_evry a
    FULL JOIN cible_nettoyee.consommation_iris_evry n ON n.id_iris = a.id_iris
UNION ALL
SELECT 'consommation_csp',
    COALESCE(a.id_csp, n.id_csp),
    'conso_moyenne_annuelle',
    ROUND(a.conso_moyenne_annuelle, 2),
    ROUND(n.conso_moyenne_annuelle, 2)
FROM cible.consommation_csp a
    FULL JOIN cible_nettoyee.consommation_csp n ON n.id_csp = a.id_csp
UNION ALL
SELECT 'consommation_csp',
    COALESCE(a.id_csp, n.id_csp),
    'salaire_moyen',
    a.salaire_moyen,
    n.salaire_moyen
FROM cible.consommation_csp a
    FULL JOIN cible_nettoyee.consommation_csp n ON n.id_csp = a.id_csp
ORDER BY 1, 3, 2;
