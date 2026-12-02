-- Audit de cohérence par règles : taux = contrôles respectés / contrôles évaluables.
-- Phase mesurée : {{ params.phase }} ('sources' avant nettoyage, 'nettoyage' après).
--   R1 consommation_benchmark : consommation dans la plage autour de la moyenne Enedis
--   R2 salaire_bornes         : salaire min <= moyen <= max
--   R3 csp_referentiel        : la CSP de la personne existe dans s3.csp
--   R4 code_postal_ville      : Paris 75001 à 75020 ou 75116, Evry-Courcouronnes 91000 ou 91080
-- Une valeur absente (complétude) ou un code postal sans 5 chiffres (conformité) n'est
-- pas évaluable : le même défaut n'est pas compté dans deux facteurs.
-- Les sources de Paris sont en W/j : elles sont converties avant la comparaison (l'écart
-- d'unité relève de l'hétérogénéité). Les tables nettoyées sont déjà en kW/j.
{% if params.phase == 'sources' %}
{% set pop1, pop2, conso1, conso2, csp = 's1.population', 's2.population', 's1.consommation', 's2.consommation', 's3.csp' %}
{% set diviseur_paris = 1000 %}
{% else %}
{% set pop1, pop2, conso1, conso2, csp = 'nettoyage.s1_population', 'nettoyage.s2_population', 'nettoyage.s1_consommation', 'nettoyage.s2_consommation', 'nettoyage.s3_csp' %}
{% set diviseur_paris = 1 %}
{% endif %}

DELETE FROM qualite.controles_coherence WHERE phase = '{{ params.phase }}';

WITH plage AS (
    SELECT kwh_an_par_site / 365 / facteur_tolerance AS mini,
        kwh_an_par_site / 365 * facteur_tolerance AS maxi
    FROM qualite.reference_consommation
    ORDER BY annee DESC
    LIMIT 1
),
consommations AS (
    SELECT 's1.consommation' AS objet, id_adr, TRIM(code_postal) AS cp,
        nb_kw_jour / {{ diviseur_paris }} AS kwh_jour,
        '^75(0(0[1-9]|1[0-9]|20)|116)$' AS cp_valide, '75001-75020, 75116' AS cp_attendu
    FROM {{ conso1 }}
    UNION ALL
    SELECT 's2.consommation', id_adr, TRIM(code_postal), nb_kw_jour,
        '^910(00|80)$', '91000, 91080'
    FROM {{ conso2 }}
),
salaires AS (
    SELECT id_csp, salaire_moyen,
        NULLIF(REGEXP_REPLACE(salaire_min, '[^0-9]', '', 'g'), '')::NUMERIC AS mini,
        NULLIF(REGEXP_REPLACE(salaire_max, '[^0-9]', '', 'g'), '')::NUMERIC AS maxi
    FROM {{ csp }}
),
personnes AS (
    SELECT 's1.population' AS objet, p.id_personne, p.csp, m.id_csp
    FROM {{ pop1 }} p
        LEFT JOIN s3.correspondance_csp m ON m.libelle_source = TRIM(p.csp)
    UNION ALL
    SELECT 's2.population', id_personne, csp, TRIM(csp)
    FROM {{ pop2 }}
)
INSERT INTO qualite.controles_coherence
SELECT '{{ params.phase }}', 'R1 consommation_benchmark', c.objet, c.id_adr,
    ROUND(c.kwh_jour, 2)::TEXT,
    ROUND(p.mini, 2) || ' à ' || ROUND(p.maxi, 2) || ' kWh/j',
    c.kwh_jour BETWEEN p.mini AND p.maxi
FROM consommations c CROSS JOIN plage p
UNION ALL
SELECT '{{ params.phase }}', 'R2 salaire_bornes', 's3.csp', id_csp,
    salaire_moyen::TEXT, mini || ' à ' || maxi,
    salaire_moyen BETWEEN mini AND maxi
FROM salaires
UNION ALL
SELECT '{{ params.phase }}', 'R3 csp_referentiel', p.objet, p.id_personne,
    p.csp, 'CSP de s3.csp',
    CASE WHEN NULLIF(TRIM(p.csp), '') IS NOT NULL
        THEN EXISTS (SELECT 1 FROM s3.csp r WHERE r.id_csp = p.id_csp) END
FROM personnes p
UNION ALL
SELECT '{{ params.phase }}', 'R4 code_postal_ville', objet, id_adr,
    cp, cp_attendu,
    CASE WHEN cp ~ '^[0-9]{5}$' THEN cp ~ cp_valide END
FROM consommations;

INSERT INTO qualite.historique_qualite (facteur, objet, metrique, valeur, unite)
SELECT 'coherence',
    '{{ params.phase }}.' || COALESCE(regle, 'toutes les règles'),
    'taux_coherence_regles',
    ROUND(100.0 * COUNT(*) FILTER (WHERE respecte) / COUNT(respecte), 2),
    '%'
FROM qualite.controles_coherence
WHERE phase = '{{ params.phase }}'
GROUP BY GROUPING SETS ((regle), ())
HAVING COUNT(respecte) > 0
RETURNING objet, metrique, valeur, unite;
