-- Conformité des adresses (Population S1 Paris, S2 Evry) : deux métriques.
-- Dénominateur : adresses renseignées (les adresses manquantes relèvent de la complétude).
--
-- 1. taux_conformite_adresse : l'adresse respecte le format de référence du projet
--      "N rue, CP Ville"   ex. "20 rue Arthur Groussier, 75010 Paris"
--    numéro (bis/ter accolé) ; rue avec au moins une lettre ; virgule ; code postal de la
--    ville (75*** Paris, 91*** Evry) ; ville (Paris, Evry-Courcouronnes).
--
-- 2. taux_adresse_complete : l'adresse contient toutes les informations, quel que soit
--    leur ordre : un numéro suivi d'une rue, le code postal de la ville, la ville.
--    Comparaison en minuscules, sans accents. Sépare un défaut de contenu (code postal
--    absent à Paris) d'un simple défaut d'ordre (Evry).
--
-- Même règle dans nettoyage/historiser_conformite_nettoyee.sql (mesure après nettoyage) :
-- toute modification doit être reportée dans les deux fichiers.
WITH adresses AS (
    SELECT 'S1' AS source, '75' AS prefixe, 'Paris' AS ville, TRIM(adresse) AS adresse
    FROM s1.population
    WHERE NULLIF(TRIM(adresse), '') IS NOT NULL
    UNION ALL
    SELECT 'S2', '91', 'Evry-Courcouronnes', TRIM(adresse)
    FROM s2.population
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
        -- numéro + rue, cherché après avoir retiré les nombres à 5 chiffres (codes postaux)
        REGEXP_REPLACE(simple, '(^|[^0-9])[0-9]{5}([^0-9]|$)', '\1\2', 'g')
            ~ '(^|[ ,])[0-9]+ ?(bis|ter)? [a-z]' AS a_numero_rue,
        simple ~ ('(^|[^0-9])' || prefixe || '[0-9]{3}([^0-9]|$)') AS a_code_postal,
        simple ~ ('(^|[ ,])' || LOWER(ville) || '([ ,]|$)') AS a_ville
    FROM texte
)
SELECT source,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE format_conforme) / NULLIF(COUNT(*), 0),
        2
    ) AS taux_conformite_adresse,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE a_numero_rue AND a_code_postal AND a_ville)
            / NULLIF(COUNT(*), 0),
        2
    ) AS taux_adresse_complete,
    COUNT(*) FILTER (WHERE format_conforme) AS nb_conformes,
    COUNT(*) FILTER (WHERE a_numero_rue AND a_code_postal AND a_ville) AS nb_completes,
    COUNT(*) AS nb_evalues
FROM evaluation
GROUP BY source
ORDER BY source;
