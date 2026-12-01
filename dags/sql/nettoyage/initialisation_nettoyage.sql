-- Initialisation des tables nettoyées (schéma nettoyage).
-- Chaque table source s1..s4 est recopiée telle quelle dans nettoyage.<source>_<table>.
-- Les sources ne sont jamais modifiées : tous les nettoyages (conformité, complétude,
-- hétérogénéité, cohérence, doublons) travaillent ensuite sur ces copies, dans l'ordre
-- de la pipeline d'amélioration. Chaque facteur y ajoute ses propres colonnes de
-- traçabilité (<colonne>_impute, <colonne>_methode, statut_...).
-- Relancer ce script repart des sources : toutes les corrections sont effacées.
CREATE SCHEMA IF NOT EXISTS nettoyage;

DROP TABLE IF EXISTS nettoyage.s1_population;
CREATE TABLE nettoyage.s1_population AS
SELECT * FROM s1.population;
ALTER TABLE nettoyage.s1_population ADD PRIMARY KEY (id_personne);

DROP TABLE IF EXISTS nettoyage.s1_consommation;
CREATE TABLE nettoyage.s1_consommation AS
SELECT * FROM s1.consommation;
ALTER TABLE nettoyage.s1_consommation ADD PRIMARY KEY (id_adr);

DROP TABLE IF EXISTS nettoyage.s2_population;
CREATE TABLE nettoyage.s2_population AS
SELECT * FROM s2.population;
ALTER TABLE nettoyage.s2_population ADD PRIMARY KEY (id_personne);

DROP TABLE IF EXISTS nettoyage.s2_consommation;
CREATE TABLE nettoyage.s2_consommation AS
SELECT * FROM s2.consommation;
ALTER TABLE nettoyage.s2_consommation ADD PRIMARY KEY (id_adr);

DROP TABLE IF EXISTS nettoyage.s3_csp;
CREATE TABLE nettoyage.s3_csp AS
SELECT * FROM s3.csp;
ALTER TABLE nettoyage.s3_csp ADD PRIMARY KEY (id_csp);

-- Pas de clé primaire : (BROCA, Paris) figure deux fois dans la source (voir creation_sources.sql).
DROP TABLE IF EXISTS nettoyage.s4_iris;
CREATE TABLE nettoyage.s4_iris AS
SELECT * FROM s4.iris;
