-- Référence externe (benchmark) et table des contrôles de cohérence.
--
-- Source : Enedis, "Bilan électrique 2024", février 2025 (édition provisoire), p. 10 :
--   "Conso. moy annuelle par site : 4 287 kWh en 2024" (clients résidentiels).
-- Enedis publie une MOYENNE, pas une plage. facteur_tolerance est un choix du projet :
-- une consommation est plausible entre moyenne / facteur et moyenne x facteur.
CREATE TABLE IF NOT EXISTS qualite.reference_consommation (
    source TEXT PRIMARY KEY,
    annee INTEGER NOT NULL,
    kwh_an_par_site NUMERIC NOT NULL,
    facteur_tolerance NUMERIC NOT NULL,
    url TEXT
);

INSERT INTO qualite.reference_consommation
VALUES ('Enedis, Bilan électrique 2024, p. 10', 2024, 4287, 5, 'https://enedis.fr/media/4542/download')
ON CONFLICT (source) DO NOTHING;

-- Une ligne par contrôle. respecte : TRUE, FALSE, ou NULL si non évaluable
-- (valeur absente ou mal formée, déjà mesurée par la complétude ou la conformité).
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
