{% include 'qualite/_contexte.sql' %}

-- Historisation de la conformité après nettoyage, dans qualite.historique_qualite.
--   * taux_conformite_cp : même règle que l'audit (conformite_cp.sql), mesurée sur les
--     tables nettoyées. Même objet avant et après : l'étape (brut, nettoye) les distingue.
--   * nb_codes_postaux_corriges : codes réparés par la forme.
--   * nb_codes_postaux_vides : codes irréparables passés à NULL (laissés à la complétude).
--   * nb_adresses_normalisees : adresses réécrites au format "N rue, CP Ville".
--   * nb_adresses_non_reconnues : adresses non décomposables (espaces corrigés seulement).
--   * taux_conformite_adresse, taux_adresse_complete : mêmes règles que l'audit
--     (audit/conformite_adresse.sql), mesurées sur les tables nettoyées. Toute
--     modification des règles doit être reportée dans les deux fichiers.
WITH adresses AS (
    SELECT 's1' AS source, '75' AS prefixe, 'Paris' AS ville, TRIM(adresse) AS adresse
    FROM nettoyage.s1_population
    WHERE NULLIF(TRIM(adresse), '') IS NOT NULL
    UNION ALL
    SELECT 's2', '91', 'Evry-Courcouronnes', TRIM(adresse)
    FROM nettoyage.s2_population
    WHERE NULLIF(TRIM(adresse), '') IS NOT NULL
),
texte AS (
    SELECT source, prefixe, ville, adresse,
        TRANSLATE(LOWER(adresse), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc') AS simple
    FROM adresses
),
evaluation AS (
    SELECT source,
        adresse ~ ('^[0-9]+(bis|ter)? [^,]*[[:alpha:]][^,]*, '
            || prefixe || '[0-9]{3} ' || ville || '$') AS format_conforme,
        REGEXP_REPLACE(simple, '(^|[^0-9])[0-9]{5}([^0-9]|$)', '\1\2', 'g')
            ~ '(^|[ ,])[0-9]+ ?(bis|ter)? [a-z]' AS a_numero_rue,
        simple ~ ('(^|[^0-9])' || prefixe || '[0-9]{3}([^0-9]|$)') AS a_code_postal,
        simple ~ ('(^|[ ,])' || LOWER(ville) || '([ ,]|$)') AS a_ville
    FROM texte
),
mesures (objet, metrique, numerateur, denominateur) AS (
    SELECT source || '.population.adresse', 'taux_conformite_adresse',
        COUNT(*) FILTER (WHERE format_conforme), COUNT(*)
    FROM evaluation GROUP BY source
    UNION ALL
    SELECT source || '.population.adresse', 'taux_adresse_complete',
        COUNT(*) FILTER (WHERE a_numero_rue AND a_code_postal AND a_ville), COUNT(*)
    FROM evaluation GROUP BY source
    UNION ALL
    SELECT 's1.consommation.code_postal', 'taux_conformite_cp',
        COUNT(*) FILTER (WHERE TRIM(code_postal) ~ '^75[0-9]{3}$'), COUNT(code_postal)
    FROM nettoyage.s1_consommation
    UNION ALL
    SELECT 's1.consommation.code_postal', 'nb_codes_postaux_corriges',
        COUNT(*) FILTER (WHERE code_postal_corrige AND code_postal_correction <> 'irreparable_vide'), NULL
    FROM nettoyage.s1_consommation
    UNION ALL
    SELECT 's1.consommation.code_postal', 'nb_codes_postaux_vides',
        COUNT(*) FILTER (WHERE code_postal_correction = 'irreparable_vide'), NULL
    FROM nettoyage.s1_consommation
    UNION ALL
    SELECT 's1.population.adresse', 'nb_adresses_normalisees',
        COUNT(*) FILTER (WHERE adresse_normalisee), NULL
    FROM nettoyage.s1_population
    UNION ALL
    SELECT 's1.population.adresse', 'nb_adresses_non_reconnues',
        COUNT(*) FILTER (WHERE adresse_format = 'non_reconnu'), NULL
    FROM nettoyage.s1_population
    UNION ALL
    SELECT 's2.consommation.code_postal', 'taux_conformite_cp',
        COUNT(*) FILTER (WHERE TRIM(code_postal) ~ '^91[0-9]{3}$'), COUNT(code_postal)
    FROM nettoyage.s2_consommation
    UNION ALL
    SELECT 's2.consommation.code_postal', 'nb_codes_postaux_corriges',
        COUNT(*) FILTER (WHERE code_postal_corrige AND code_postal_correction <> 'irreparable_vide'), NULL
    FROM nettoyage.s2_consommation
    UNION ALL
    SELECT 's2.consommation.code_postal', 'nb_codes_postaux_vides',
        COUNT(*) FILTER (WHERE code_postal_correction = 'irreparable_vide'), NULL
    FROM nettoyage.s2_consommation
    UNION ALL
    SELECT 's2.population.adresse', 'nb_adresses_normalisees',
        COUNT(*) FILTER (WHERE adresse_normalisee), NULL
    FROM nettoyage.s2_population
    UNION ALL
    SELECT 's2.population.adresse', 'nb_adresses_non_reconnues',
        COUNT(*) FILTER (WHERE adresse_format = 'non_reconnu'), NULL
    FROM nettoyage.s2_population
)
INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite)
SELECT 'conformite', m.objet, m.metrique, 'nettoye',
    -- une métrique sans dénominateur est un nombre, pas un taux
    CASE WHEN d.unite = '%' THEN ROUND(100.0 * m.numerateur / NULLIF(m.denominateur, 0), 2)
        ELSE m.numerateur END,
    CASE WHEN d.unite = '%' THEN m.numerateur END,
    m.denominateur,
    d.unite
FROM mesures m
    JOIN qualite.metrique d ON d.metrique = m.metrique
{% include 'qualite/_sans_doublon.sql' %}
RETURNING objet, metrique, etape, valeur, unite;
