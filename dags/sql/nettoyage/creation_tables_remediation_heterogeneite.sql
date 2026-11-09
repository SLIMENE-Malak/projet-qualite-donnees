-- ============================================================
-- Tables de remédiation et de traçabilité pour l'hétérogénéité d'échelle
-- Facteur 3 : Hétérogénéité d'échelle (Consommation Paris vs Évry)
-- ============================================================

CREATE SCHEMA IF NOT EXISTS nettoyage;
CREATE SCHEMA IF NOT EXISTS qualite;

-- 1. Table propre : Consommation de Paris harmonisée en kW/j (facteur 10^-3)
CREATE TABLE IF NOT EXISTS nettoyage.consommation_paris_harmonisee (
    id_adr TEXT PRIMARY KEY,
    n TEXT,
    nom_rue TEXT,
    code_postal TEXT,
    nb_w_jour_initial NUMERIC,
    nb_kw_jour_harmonise NUMERIC NOT NULL,
    unite_initiale VARCHAR(20) DEFAULT 'W/j',
    unite_harmonisee VARCHAR(20) DEFAULT 'kW/j',
    facteur_conversion NUMERIC DEFAULT 0.001,
    date_harmonisation TIMESTAMP NOT NULL DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
);

-- 2. Journal de suivi et de traçabilité des remédiations d'hétérogénéité
CREATE TABLE IF NOT EXISTS qualite.remediation_heterogeneite_suivi (
    id_suivi BIGSERIAL PRIMARY KEY,
    table_source VARCHAR(100) NOT NULL,
    colonne VARCHAR(100) NOT NULL,
    unite_initiale VARCHAR(20) NOT NULL,
    unite_cible VARCHAR(20) NOT NULL,
    facteur_conversion NUMERIC NOT NULL,
    nb_lignes_converties INTEGER NOT NULL,
    moyenne_avant_paris NUMERIC NOT NULL,
    moyenne_apres_paris NUMERIC NOT NULL,
    ratio_avant NUMERIC NOT NULL,
    ratio_apres NUMERIC NOT NULL,
    statut VARCHAR(50) NOT NULL,
    date_traitement TIMESTAMP NOT NULL DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
);

