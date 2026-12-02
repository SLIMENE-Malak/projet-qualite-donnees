{% include 'qualite/_contexte.sql' %}

-- Audit de cohérence INTER-TABLE : chaque règle croise deux tables.
-- Taux = contrôles respectés / contrôles évaluables.
-- Phase mesurée : {{ params.phase }} ('sources' avant nettoyage, 'nettoyage' après).
--   R1 population_csp         : la CSP de la personne existe dans s3.csp
--   R2 population_consommation: l'adresse de la personne correspond à un logement
--   R3 consommation_iris      : la rue du logement est rattachée à un IRIS de sa ville
--   R4 population_paris_evry  : une même personne (nom, prénom) a la même CSP dans les deux villes
-- Les liens absents ne sont pas réparés par le nettoyage : on n'invente ni logement, ni
-- IRIS, ni CSP. Le taux peut donc rester le même après nettoyage.
-- Une valeur absente n'est pas évaluable (elle relève de la complétude).
{% if params.phase == 'sources' %}
{% set prefixe1, prefixe2, iris = 's1.', 's2.', 's4.iris' %}
{% else %}
{% set prefixe1, prefixe2, iris = 'nettoyage.s1_', 'nettoyage.s2_', 'nettoyage.s4_iris' %}
{% endif %}

DELETE FROM qualite.controles_coherence WHERE phase = '{{ params.phase }}';

WITH personnes AS (
{% for source, prefixe in [('s1', prefixe1), ('s2', prefixe2)] %}
    SELECT '{{ source }}' AS source, p.id_personne, p.csp, p.adresse,
        LOWER(TRIM(p.nom)) || ' ' || LOWER(TRIM(p.prenom)) AS identite,
        {% if source == 's1' %}m.id_csp{% else %}TRIM(p.csp){% endif %} AS id_csp,
{% if params.phase == 'sources' %}
        REGEXP_MATCH(
            TRANSLATE(LOWER(TRIM(p.adresse)), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc'),
            '(\d+(?:\s?(?:bis|ter))?)\s+([^0-9,]+)$'
        ) AS adr
{% else %}
        ARRAY[
            p.adresse_numero,
            TRANSLATE(LOWER(p.adresse_rue), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc')
        ] AS adr
{% endif %}
    FROM {{ prefixe }}population p
        LEFT JOIN s3.correspondance_csp m ON m.libelle_source = TRIM(p.csp)
    {% if not loop.last %}UNION ALL{% endif %}
{% endfor %}
),
logements AS (
    SELECT 's1' AS source, 'Paris' AS ville, id_adr,
        LOWER(TRIM(n)) AS n, LOWER(TRIM(nom_rue)) AS rue
    FROM {{ prefixe1 }}consommation
    UNION ALL
    SELECT 's2', 'Evry-Courcouronnes', id_adr, LOWER(TRIM(n)), LOWER(TRIM(nom_rue))
    FROM {{ prefixe2 }}consommation
)
INSERT INTO qualite.controles_coherence
SELECT '{{ params.phase }}', 'R1 population_csp', source || '.population', id_personne,
    csp, 'CSP présente dans s3.csp',
    CASE WHEN NULLIF(TRIM(csp), '') IS NOT NULL
        THEN EXISTS (SELECT 1 FROM s3.csp r WHERE r.id_csp = p.id_csp) END
FROM personnes p
UNION ALL
SELECT '{{ params.phase }}', 'R2 population_consommation', source || '.population', id_personne,
    adresse, 'logement de même numéro et même rue',
    CASE WHEN NULLIF(TRIM(adresse), '') IS NOT NULL
        THEN EXISTS (
            SELECT 1 FROM logements l
            WHERE l.source = p.source
                AND REPLACE(p.adr[1], ' ', '') = l.n
                AND RIGHT(' ' || TRIM(p.adr[2]), LENGTH(l.rue) + 1) = ' ' || l.rue
        ) END
FROM personnes p
UNION ALL
SELECT '{{ params.phase }}', 'R3 consommation_iris', source || '.consommation', id_adr,
    rue, 'rue présente dans IRIS (' || ville || ')',
    CASE WHEN NULLIF(rue, '') IS NOT NULL
        THEN EXISTS (
            SELECT 1 FROM {{ iris }} i
            WHERE i.id_ville = l.ville
                AND RIGHT(' ' || l.rue, LENGTH(TRIM(i.id_rue)) + 1) = ' ' || LOWER(TRIM(i.id_rue))
        ) END
FROM logements l
UNION ALL
SELECT '{{ params.phase }}', 'R4 population_paris_evry', 's1.population <-> s2.population',
    a.id_personne || ' / ' || b.id_personne,
    a.id_csp || ' / ' || b.id_csp, 'même CSP dans les deux villes',
    a.id_csp = b.id_csp
FROM personnes a
    JOIN personnes b ON b.identite = a.identite AND a.source = 's1' AND b.source = 's2';

INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite)
SELECT 'coherence',
    'inter-table.' || COALESCE(regle, 'toutes les règles'),
    'taux_coherence_inter_table',
    '{% if params.phase == "sources" %}brut{% else %}nettoye{% endif %}',
    ROUND(100.0 * COUNT(*) FILTER (WHERE respecte) / COUNT(respecte), 2),
    COUNT(*) FILTER (WHERE respecte),
    COUNT(respecte),
    '%'
FROM qualite.controles_coherence
WHERE phase = '{{ params.phase }}'
GROUP BY GROUPING SETS ((regle), ())
HAVING COUNT(respecte) > 0
{% include 'qualite/_sans_doublon.sql' %}
RETURNING objet, metrique, etape, valeur, unite;
