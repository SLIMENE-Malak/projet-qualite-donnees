-- Ratio d'échelle final : même formule que l'audit (moyenne Evry / moyenne Paris), sur les
-- tables nettoyées, une fois Paris converti et les valeurs aberrantes en quarantaine.
{% include 'qualite/_contexte.sql' %}

INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite)
SELECT 'heterogeneite', 's1.consommation.nb_kw_jour <-> s2.consommation.nb_kw_jour', 'ratio_echelle', 'final',
    ROUND(e.moyenne / NULLIF(p.moyenne, 0), 4), ROUND(e.moyenne, 4), ROUND(p.moyenne, 4), 'ratio'
FROM (SELECT AVG(nb_kw_jour) AS moyenne FROM nettoyage.s2_consommation) e
    CROSS JOIN (SELECT AVG(nb_kw_jour) AS moyenne FROM nettoyage.s1_consommation) p
{% include 'qualite/_sans_doublon.sql' %}
RETURNING objet, metrique, etape, valeur, unite;
