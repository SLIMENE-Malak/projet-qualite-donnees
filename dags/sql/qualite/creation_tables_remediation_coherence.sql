-- ============================================================
-- Tables de suivi, de quarantaine et de remédiation
-- pour la cohérence inter-table (Population x CSP x Consommation)
-- ============================================================

CREATE SCHEMA IF NOT EXISTS qualite;

-- 1. Table de traçabilité des anomalies et des remédiations
CREATE TABLE IF NOT EXISTS qualite.anomalies_coherence_suivi (
    id_suivi BIGSERIAL PRIMARY KEY,
    id_enregistrement TEXT NOT NULL,
    ville VARCHAR(50),
    tables_impliquees VARCHAR(200) NOT NULL,
    colonnes_impliquees VARCHAR(200) NOT NULL,
    nature_anomalie VARCHAR(100) NOT NULL,
    gravite VARCHAR(20) NOT NULL,
    cause_identifiee TEXT NOT NULL,
    regle_appliquee TEXT NOT NULL,
    valeur_initiale TEXT,
    valeur_corrigee TEXT,
    methode_correction VARCHAR(100) NOT NULL,
    statut VARCHAR(50) NOT NULL,
    date_traitement TIMESTAMP NOT NULL DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
);

-- 2. Table de quarantaine des enregistrements suspects
CREATE TABLE IF NOT EXISTS qualite.quarantaine_coherence (
    id_quarantaine BIGSERIAL PRIMARY KEY,
    id_personne TEXT NOT NULL,
    ville VARCHAR(50),
    nom TEXT,
    prenom TEXT,
    id_csp TEXT,
    salaire_moyen NUMERIC,
    nb_kw_jour_mesure NUMERIC,
    score_anomalie NUMERIC,
    motif_quarantaine TEXT NOT NULL,
    valeur_recommandee NUMERIC,
    date_mise_en_quarantaine TIMESTAMP NOT NULL DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
);

-- 3. Table des données assainies / validées après processus de cohérence
CREATE TABLE IF NOT EXISTS qualite.donnees_coherentes_nettoyees (
    id_personne TEXT PRIMARY KEY,
    ville VARCHAR(50) NOT NULL,
    nom TEXT,
    prenom TEXT,
    id_csp TEXT,
    csp_libelle TEXT,
    salaire_moyen NUMERIC,
    nb_kw_jour NUMERIC,
    score_anomalie NUMERIC,
    is_coherent BOOLEAN NOT NULL,
    statut_remediation VARCHAR(50) NOT NULL,
    date_validation TIMESTAMP NOT NULL DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
);


-- is_coherent NULL : ligne non evaluable (CSP hors referentiel ou donnee manquante)
ALTER TABLE qualite.donnees_coherentes_nettoyees
    ALTER COLUMN is_coherent DROP NOT NULL;
