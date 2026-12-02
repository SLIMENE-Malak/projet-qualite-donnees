-- Une mesure refaite dans la même exécution remplace la précédente (relance d'une tâche).
ON CONFLICT (id_execution, objet, metrique, etape) DO UPDATE
SET valeur = EXCLUDED.valeur,
    numerateur = EXCLUDED.numerateur,
    denominateur = EXCLUDED.denominateur,
    parametres = EXCLUDED.parametres,
    date_mesure = EXCLUDED.date_mesure
