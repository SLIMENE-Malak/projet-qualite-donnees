-- Fiches concernées par un doublon après nettoyage, et clés IRIS ambiguës
-- (vérification, démonstration).
SELECT id_personne_unifie, 's1' AS source, id_personne, nom, prenom, adresse,
    statut_doublon, poids, regle_doublon
FROM nettoyage.s1_population
WHERE statut_doublon <> 'unique'
UNION ALL
SELECT id_personne_unifie, 's2', id_personne, nom, prenom, adresse,
    statut_doublon, poids, regle_doublon
FROM nettoyage.s2_population
WHERE statut_doublon <> 'unique'
UNION ALL
SELECT 'iris:' || LOWER(TRIM(id_rue)) || ',' || id_ville, 's4', id_iris, NULL, NULL, NULL,
    statut_cle, NULL, 'Rue rattachée à plusieurs IRIS, conservée dans chacun'
FROM nettoyage.s4_iris
WHERE statut_cle <> 'unique'
ORDER BY 1, 2;
