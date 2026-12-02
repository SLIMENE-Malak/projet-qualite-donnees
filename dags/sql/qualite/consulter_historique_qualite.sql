-- Mesures rattachées à une exécution (les plus récentes d'abord), à l'heure de Paris.
-- Pour comparer avant et après : qualite.v_avant_apres.
SELECT
    h.id_mesure,
    h.date_mesure AT TIME ZONE 'UTC' AT TIME ZONE 'Europe/Paris' AS date_mesure,
    h.id_execution,
    h.facteur,
    h.objet,
    h.metrique,
    h.etape,
    h.valeur,
    h.numerateur,
    h.denominateur,
    h.unite
FROM qualite.historique_qualite h
WHERE h.id_execution IS NOT NULL
ORDER BY h.id_mesure DESC
LIMIT 300;
