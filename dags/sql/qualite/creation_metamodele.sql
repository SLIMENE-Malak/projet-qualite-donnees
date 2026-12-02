-- METAMODELE DE QUALITE : quatre tables, une question chacune.
--   execution          : quand, quelle pipeline, sur quelles données, avec quel résultat ?
--   metrique           : que mesure-t-on et comment (définition, formule, sens) ?
--   historique_qualite : quel résultat, sur quel objet, à quelle étape ?
--   correction         : qu'a-t-on changé, et pourquoi ?
-- Script idempotent. L'historique antérieur est conservé : ses lignes n'ont pas
-- d'id_execution et sont ignorées par les vues.

-- ============================================================
-- 1. EXECUTION
-- ============================================================
CREATE TABLE IF NOT EXISTS qualite.execution (
    id_execution TEXT PRIMARY KEY,
    pipeline TEXT NOT NULL,
    date_debut TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    date_fin TIMESTAMPTZ,
    statut TEXT NOT NULL CHECK (statut IN ('en_cours', 'succes', 'echec', 'dag_isole')),
    version_sources JSONB   -- par table source : nombre de lignes et empreinte du contenu
);

-- ============================================================
-- 2. METRIQUE (dictionnaire)
-- ============================================================
CREATE TABLE IF NOT EXISTS qualite.metrique (
    metrique VARCHAR(100) PRIMARY KEY,
    facteur VARCHAR(50) NOT NULL,
    definition TEXT NOT NULL,
    formule TEXT NOT NULL,
    unite VARCHAR(20) NOT NULL,
    sens TEXT NOT NULL CHECK (sens IN ('plus_haut', 'plus_bas', 'proche_de_1', 'information'))
);

INSERT INTO qualite.metrique (metrique, facteur, definition, formule, unite, sens)
VALUES
    ('taux_completude', 'completude', 'Part des valeurs renseignées d''une colonne', 'valeurs non vides / lignes x 100', '%', 'plus_haut'),
    ('taux_imputation', 'completude', 'Part des valeurs estimées par le nettoyage', 'valeurs estimées / lignes x 100', '%', 'information'),
    ('nb_lignes', 'completude', 'Nombre de lignes d''une table cible', 'nombre de lignes', 'lignes', 'information'),
    ('taux_couverture_csp', 'completude', 'Part des CSP du référentiel présentes dans la cible', 'CSP de la cible / CSP de s3.csp x 100', '%', 'plus_haut'),
    ('taux_conformite_cp', 'conformite', 'Codes postaux à 5 chiffres avec le préfixe de la ville', 'codes conformes / codes renseignés x 100', '%', 'plus_haut'),
    ('taux_conformite_adresse', 'conformite', 'Adresses au format "N rue, CP Ville"', 'adresses conformes / adresses renseignées x 100', '%', 'plus_haut'),
    ('taux_adresse_complete', 'conformite', 'Adresses contenant numéro, rue, code postal et ville', 'adresses complètes / adresses renseignées x 100', '%', 'plus_haut'),
    ('nb_codes_postaux_corriges', 'conformite', 'Codes postaux réparés par la forme', 'nombre de codes corrigés', 'lignes', 'information'),
    ('nb_codes_postaux_vides', 'conformite', 'Codes postaux irréparables passés à NULL', 'nombre de codes vidés', 'lignes', 'information'),
    ('nb_adresses_normalisees', 'conformite', 'Adresses réécrites au format unique', 'nombre d''adresses modifiées', 'lignes', 'information'),
    ('nb_adresses_non_reconnues', 'conformite', 'Adresses impossibles à décomposer', 'nombre d''adresses non reconnues', 'lignes', 'information'),
    ('taux_redondance', 'doublons', 'Part des fiches en trop', '100 - taux d''unicité', '%', 'plus_bas'),
    ('taux_unicite', 'doublons', 'Personnes distinctes parmi les fiches comptées', 'personnes distinctes / somme des poids des fiches x 100 (poids 1 avant nettoyage)', '%', 'plus_haut'),
    ('nb_doublons_certains', 'doublons', 'Paires : identité exacte et CSP concordante', 'nombre de paires', 'paires', 'information'),
    ('nb_doublons_probables', 'doublons', 'Paires à vérifier', 'nombre de paires', 'paires', 'information'),
    ('nb_doublons_resolus', 'doublons', 'Paires certaines fusionnées (règles R1 à R3)', 'nombre de paires', 'paires', 'information'),
    ('nb_personnes_distinctes', 'doublons', 'Personnes réelles après déduplication', 'nombre d''identifiants unifiés', 'personnes', 'information'),
    ('taux_unicite_cle', 'doublons', 'Unicité de la clé (id_rue, id_ville) d''IRIS', 'clés distinctes / lignes x 100', '%', 'plus_haut'),
    ('nb_cles_dupliquees', 'doublons', 'Clés portées par plusieurs lignes d''IRIS', 'nombre de clés', 'cles', 'plus_bas'),
    ('ratio_echelle', 'heterogeneite', 'Ecart d''unité entre Evry et Paris', 'moyenne NB_KW_Jour Evry / moyenne NB_KW_Jour Paris', 'ratio', 'proche_de_1'),
    ('ratio_echelle_hors_aberrantes', 'heterogeneite', 'Ecart d''unité, sans les valeurs d''Evry >= 100', 'moyenne Evry (< 100) / moyenne Paris', 'ratio', 'proche_de_1'),
    ('taux_harmonisation_echelle', 'heterogeneite', 'Lignes de Paris converties en kW', 'lignes converties / lignes à convertir x 100', '%', 'plus_haut'),
    ('nb_lignes_harmonisees', 'heterogeneite', 'Lignes de Paris converties en kW', 'nombre de lignes', 'lignes', 'information'),
    ('taux_coherence_inter_table', 'coherence', 'Liens et accords entre tables respectés (règles R1 à R4)', 'contrôles respectés / contrôles évaluables x 100', '%', 'plus_haut'),
    ('nb_cas_atypiques_isolation_forest', 'coherence', 'Combinaisons CSP / salaire / consommation à vérifier', 'nombre de lignes jugées atypiques (dépend des paramètres enregistrés)', 'cas', 'information'),
    ('nb_anomalies_detectees', 'coherence', 'Cas suivis par le nettoyage de la cohérence', 'nombre de cas', 'anomalies', 'information'),
    ('nb_hors_champ', 'coherence', 'Personnes dont la CSP est hors du référentiel', 'nombre de cas', 'anomalies', 'information'),
    ('nb_mises_en_quarantaine', 'coherence', 'Consommations écartées des cibles', 'nombre de cas', 'anomalies', 'information'),
    ('nb_en_attente_revue', 'coherence', 'Cas atypiques à vérifier par une personne', 'nombre de cas', 'anomalies', 'information')
ON CONFLICT (metrique) DO UPDATE
SET facteur = EXCLUDED.facteur,
    definition = EXCLUDED.definition,
    formule = EXCLUDED.formule,
    unite = EXCLUDED.unite,
    sens = EXCLUDED.sens;

-- ============================================================
-- 3. HISTORIQUE_QUALITE (table existante, élargie)
-- ============================================================
ALTER TABLE qualite.historique_qualite
    ADD COLUMN IF NOT EXISTS id_execution TEXT REFERENCES qualite.execution
        DEFAULT NULLIF(current_setting('qualite.id_execution', true), ''),
    ADD COLUMN IF NOT EXISTS dag_id TEXT
        DEFAULT NULLIF(current_setting('qualite.dag_id', true), ''),
    ADD COLUMN IF NOT EXISTS etape TEXT CHECK (etape IN ('brut', 'nettoye', 'final')),
    ADD COLUMN IF NOT EXISTS numerateur NUMERIC,
    ADD COLUMN IF NOT EXISTS denominateur NUMERIC,
    ADD COLUMN IF NOT EXISTS parametres JSONB,
    ALTER COLUMN valeur DROP NOT NULL;

-- NOT VALID : toute nouvelle mesure doit exister dans le dictionnaire ; les anciennes
-- lignes, dont certaines métriques ont disparu, sont conservées sans être contrôlées.
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'historique_metrique_fk') THEN
        ALTER TABLE qualite.historique_qualite
            ADD CONSTRAINT historique_metrique_fk
            FOREIGN KEY (metrique) REFERENCES qualite.metrique (metrique) NOT VALID;
        ALTER TABLE qualite.historique_qualite
            ADD CONSTRAINT historique_etape_obligatoire
            CHECK (id_execution IS NULL OR etape IS NOT NULL);
    END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS historique_mesure_unique
    ON qualite.historique_qualite (id_execution, objet, metrique, etape);

-- ============================================================
-- 4. CORRECTION
-- ============================================================
CREATE TABLE IF NOT EXISTS qualite.correction (
    id_correction BIGSERIAL PRIMARY KEY,
    id_execution TEXT NOT NULL REFERENCES qualite.execution,
    facteur VARCHAR(50) NOT NULL,
    objet VARCHAR(200) NOT NULL,
    identifiant TEXT NOT NULL,
    action TEXT NOT NULL CHECK (action IN ('corrige', 'estime', 'converti', 'fusionne', 'ecarte', 'signale')),
    valeur_avant TEXT,
    valeur_apres TEXT,
    methode TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS correction_execution ON qualite.correction (id_execution);

-- ============================================================
-- 5. VUES DE CONSULTATION
-- ============================================================

-- Dernière valeur de chaque mesure, sur les exécutions réussies de pipelines
CREATE OR REPLACE VIEW qualite.v_derniere_mesure AS
SELECT DISTINCT ON (h.objet, h.metrique, h.etape)
    h.facteur, h.objet, h.metrique, h.etape, h.valeur, h.numerateur, h.denominateur,
    m.unite, m.sens, h.parametres, h.id_execution, h.id_mesure,
    h.date_mesure AT TIME ZONE 'UTC' AT TIME ZONE 'Europe/Paris' AS date_mesure,
    e.version_sources
FROM qualite.historique_qualite h
    JOIN qualite.execution e ON e.id_execution = h.id_execution AND e.statut = 'succes'
    JOIN qualite.metrique m ON m.metrique = h.metrique
ORDER BY h.objet, h.metrique, h.etape, h.id_mesure DESC;

-- Avant / après de tous les facteurs, en une seule requête
CREATE OR REPLACE VIEW qualite.v_avant_apres AS
SELECT a.facteur, a.objet, a.metrique, a.valeur AS avant, p.valeur AS apres, a.unite,
    CASE
        WHEN a.sens = 'information' THEN 'information'
        WHEN a.valeur = p.valeur THEN 'stable'
        WHEN (a.sens = 'plus_haut' AND p.valeur > a.valeur)
            OR (a.sens = 'plus_bas' AND p.valeur < a.valeur)
            OR (a.sens = 'proche_de_1' AND ABS(p.valeur - 1) < ABS(a.valeur - 1)) THEN 'amelioration'
        ELSE 'degradation'
    END AS evolution,
    a.version_sources = p.version_sources AS memes_sources,
    a.date_mesure AS date_avant, p.date_mesure AS date_apres
FROM qualite.v_derniere_mesure a
    JOIN LATERAL (
        SELECT * FROM qualite.v_derniere_mesure d
        WHERE d.objet = a.objet AND d.metrique = a.metrique AND d.etape <> 'brut'
        ORDER BY d.id_mesure DESC
        LIMIT 1
    ) p ON TRUE
WHERE a.etape = 'brut';

-- Tout ce qui s'est passé pendant une exécution : mesures et corrections
CREATE OR REPLACE VIEW qualite.v_fiche_execution AS
SELECT e.id_execution, e.pipeline, e.statut,
    (e.date_debut AT TIME ZONE 'Europe/Paris')::TIMESTAMP(0) AS date_debut,
    l.type, l.facteur, l.objet, l.quoi, l.etape, l.resultat, l.comment
FROM qualite.execution e
    JOIN (
        SELECT h.id_execution, 'mesure' AS type, h.facteur, h.objet, h.metrique AS quoi, h.etape,
            CONCAT_WS(' ', TRIM_SCALE(h.valeur)::TEXT, m.unite,
                '(' || TRIM_SCALE(h.numerateur) || ' / ' || TRIM_SCALE(h.denominateur) || ')') AS resultat,
            CONCAT_WS(' ; paramètres : ', m.formule, h.parametres::TEXT) AS comment
        FROM qualite.historique_qualite h
            JOIN qualite.metrique m ON m.metrique = h.metrique
        UNION ALL
        SELECT id_execution, 'correction', facteur, objet || ' [' || identifiant || ']', action, NULL,
            COALESCE(valeur_avant, 'vide') || ' -> ' || COALESCE(valeur_apres, 'vide'), methode
        FROM qualite.correction
    ) l ON l.id_execution = e.id_execution;

-- Evolution d'une métrique au fil des exécutions réussies
CREATE OR REPLACE VIEW qualite.v_evolution AS
SELECT h.facteur, h.objet, h.metrique, h.etape, h.valeur, m.unite,
    (e.date_debut AT TIME ZONE 'Europe/Paris')::TIMESTAMP(0) AS date_execution,
    e.pipeline, e.id_execution
FROM qualite.historique_qualite h
    JOIN qualite.execution e ON e.id_execution = h.id_execution AND e.statut = 'succes'
    JOIN qualite.metrique m ON m.metrique = h.metrique;
