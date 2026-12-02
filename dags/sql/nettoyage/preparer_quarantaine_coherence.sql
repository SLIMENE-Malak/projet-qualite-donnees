-- Colonnes de quarantaine, et annulation de la quarantaine d'une exécution précédente :
-- la valeur mesurée est remise en place pour être réévaluée (relance sans effet cumulé).
-- Une éventuelle imputation faite entre-temps sur cette ligne est annulée.
ALTER TABLE nettoyage.s1_consommation
    ADD COLUMN IF NOT EXISTS coherence_quarantaine BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS nb_kw_jour_quarantaine NUMERIC;

ALTER TABLE nettoyage.s2_consommation
    ADD COLUMN IF NOT EXISTS coherence_quarantaine BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS nb_kw_jour_quarantaine NUMERIC;

UPDATE nettoyage.s1_consommation
SET nb_kw_jour = nb_kw_jour_quarantaine, nb_kw_jour_quarantaine = NULL,
    coherence_quarantaine = FALSE, nb_kw_jour_impute = FALSE, nb_kw_jour_methode = NULL
WHERE coherence_quarantaine;

UPDATE nettoyage.s2_consommation
SET nb_kw_jour = nb_kw_jour_quarantaine, nb_kw_jour_quarantaine = NULL,
    coherence_quarantaine = FALSE, nb_kw_jour_impute = FALSE, nb_kw_jour_methode = NULL
WHERE coherence_quarantaine;
