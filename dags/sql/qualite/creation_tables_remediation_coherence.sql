-- ============================================================
-- Création des tables de remédiation pour la cohérence inter-table
-- Schéma : qualite
-- ============================================================

-- Table de suivi des anomalies détectées et de leurs corrections
CREATE TABLE IF NOT EXISTS qualite.anomalies_coherence_suivi (
    id                  SERIAL PRIMARY KEY,
    id_enregistrement   TEXT,
    ville               TEXT,
    tables_impliquees   TEXT,
    colonnes_impliquees TEXT,
    nature_anomalie     TEXT,
    gravite             TEXT,
    cause_identifiee    TEXT,
    regle_appliquee     TEXT,
    valeur_initiale     TEXT,
    valeur_corrigee     TEXT,
    methode_correction  TEXT,
    statut              TEXT,
    date_traitement     TIMESTAMP DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
);

-- Table de quarantaine des enregistrements trop aberrants pour être corrigés automatiquement
CREATE TABLE IF NOT EXISTS qualite.quarantaine_coherence (
    id                  SERIAL PRIMARY KEY,
    id_personne         TEXT,
    ville               TEXT,
    nom                 TEXT,
    prenom              TEXT,
    id_csp              TEXT,
    salaire_moyen       NUMERIC,
    nb_kw_jour_mesure   NUMERIC,
    score_anomalie      NUMERIC,
    motif_quarantaine   TEXT,
    valeur_recommandee  NUMERIC,
    date_mise_en_quar   TIMESTAMP DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
);

-- Table des données nettoyées et validées prêtes pour la production
CREATE TABLE IF NOT EXISTS qualite.donnees_coherentes_nettoyees (
    id                  SERIAL PRIMARY KEY,
    id_personne         TEXT,
    ville               TEXT,
    nom                 TEXT,
    prenom              TEXT,
    id_csp              TEXT,
    csp_libelle         TEXT,
    salaire_moyen       NUMERIC,
    nb_kw_jour          NUMERIC,
    score_anomalie      NUMERIC,
    is_coherent         BOOLEAN,
    statut_remediation  TEXT,
    date_nettoyage      TIMESTAMP DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
);

