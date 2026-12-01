-- Cible nettoyée : Consommation_IRIS_Paris (ID_IRIS, Conso_moyenne_annuelle)
-- Même calcul que cibles/consommation_iris_paris.sql, mais à partir des tables nettoyées :
--   * nettoyage.s1_consommation : valeurs imputées (nb_kw_jour_impute) incluses ;
--   * nettoyage.s4_iris : doublons exacts retirés ; une rue à clé ambiguë (BROCA)
--     reste comptée dans ses deux IRIS, la source ne permettant pas de choisir.
-- Une ligne sans nom de rue ne peut être rattachée à aucun IRIS.
-- Le schéma cible_nettoyee est créé par la tâche creer_schema (avant les calculs en parallèle).

DROP TABLE IF EXISTS cible_nettoyee.consommation_iris_paris;
CREATE TABLE cible_nettoyee.consommation_iris_paris AS
WITH iris_paris AS (
    SELECT DISTINCT LOWER(TRIM(id_rue)) AS rue,
        id_iris
    FROM nettoyage.s4_iris
    WHERE id_ville = 'Paris'
)
SELECT i.id_iris,
    AVG(c.nb_kw_jour * 365) AS conso_moyenne_annuelle
FROM iris_paris i
    JOIN nettoyage.s1_consommation c ON LOWER(TRIM(c.nom_rue)) = i.rue
GROUP BY i.id_iris;
ALTER TABLE cible_nettoyee.consommation_iris_paris ADD PRIMARY KEY (id_iris);
