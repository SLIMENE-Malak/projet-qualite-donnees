-- Une ligne par controle de coherence inter-table (audit/regles_coherence.sql).
-- respecte : TRUE, FALSE, ou NULL si non evaluable (valeur absente, mesuree par la completude).
CREATE TABLE IF NOT EXISTS qualite.controles_coherence (
    phase TEXT NOT NULL,
    regle TEXT NOT NULL,
    objet TEXT NOT NULL,
    identifiant TEXT NOT NULL,
    valeur TEXT,
    attendu TEXT,
    respecte BOOLEAN,
    PRIMARY KEY (phase, regle, objet, identifiant)
);