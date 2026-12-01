-- Cible nettoyée : Consommation_IRIS_Evry (ID_IRIS, Conso_moyenne_annuelle)
-- Même calcul que cibles/consommation_iris_evry.sql, mais à partir des tables nettoyées :
-- les consommations imputées par la complétude entrent dans les moyennes. Un IRIS dont
-- tous les logements étaient vides (Parc aux Lievres) obtient ainsi une valeur.
-- id_rue sans type de voie ("aguado") est comparé à la fin de nom_rue ("BOULEVARD AGUADO").
-- Le schéma cible_nettoyee est créé par la tâche creer_schema (avant les calculs en parallèle).

DROP TABLE IF EXISTS cible_nettoyee.consommation_iris_evry;
CREATE TABLE cible_nettoyee.consommation_iris_evry AS
WITH iris_evry AS (
    SELECT DISTINCT LOWER(TRIM(id_rue)) AS rue,
        id_iris
    FROM nettoyage.s4_iris
    WHERE id_ville = 'Evry-Courcouronnes'
)
SELECT i.id_iris,
    AVG(c.nb_kw_jour * 365) AS conso_moyenne_annuelle
FROM iris_evry i
    JOIN nettoyage.s2_consommation c
        ON RIGHT(' ' || LOWER(TRIM(c.nom_rue)), LENGTH(i.rue) + 1) = ' ' || i.rue
GROUP BY i.id_iris;
ALTER TABLE cible_nettoyee.consommation_iris_evry ADD PRIMARY KEY (id_iris);
