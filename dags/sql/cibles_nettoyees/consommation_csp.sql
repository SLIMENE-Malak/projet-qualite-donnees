-- Cible nettoyée : Consommation_CSP (ID_CSP, Conso_moyenne_annuelle, Salaire_Moyen)
-- Même rattachement personne -> logement que cibles/consommation_csp.sql (numéro + fin de
-- la rue = nom_rue), mais à partir des tables nettoyées :
--   * numéro et rue : colonnes adresse_numero et adresse_rue, décomposées par le
--     nettoyage de conformité (l'adresse y est réécrite "N rue, CP Ville") ;
--   * id_csp : CSP traduite par la complétude (Paris et Evry au même format) ; une
--     personne non classable (Etudiant, Retraitée) sort du calcul ;
--   * adresse inconnue : la personne ne peut être rattachée à aucun logement ;
--   * nb_kw_jour : valeurs imputées incluses ;
--   * salaire_moyen : valeur estimée pour la CSP 6 (nettoyage.s3_csp) ;
--   * poids (nettoyage des doublons) : une personne présente à Paris et à Evry compte
--     une seule fois au total. Moyenne pondérée = somme(conso x poids) / somme(poids).
-- Les rattachements sont réunis avant la moyenne : pas de moyenne de moyennes.
-- Le schéma cible_nettoyee est créé par la tâche creer_schema (avant les calculs en parallèle).

DROP TABLE IF EXISTS cible_nettoyee.consommation_csp;
CREATE TABLE cible_nettoyee.consommation_csp AS
WITH personnes AS (
    SELECT 's1' AS source, id_csp, poids,
        ARRAY[
            adresse_numero,
            TRANSLATE(LOWER(adresse_rue), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc')
        ] AS adr
    FROM nettoyage.s1_population
    WHERE id_csp IS NOT NULL AND poids > 0
    UNION ALL
    SELECT 's2', id_csp, poids,
        ARRAY[
            adresse_numero,
            TRANSLATE(LOWER(adresse_rue), 'àâäáéèêëíîïóôöúùûüÿç', 'aaaaeeeeiiiooouuuuyc')
        ]
    FROM nettoyage.s2_population
    WHERE id_csp IS NOT NULL AND poids > 0
),
logements AS (
    SELECT 's1' AS source, LOWER(TRIM(n)) AS n, LOWER(TRIM(nom_rue)) AS rue, nb_kw_jour
    FROM nettoyage.s1_consommation
    WHERE nb_kw_jour IS NOT NULL
    UNION ALL
    SELECT 's2', LOWER(TRIM(n)), LOWER(TRIM(nom_rue)), nb_kw_jour
    FROM nettoyage.s2_consommation
    WHERE nb_kw_jour IS NOT NULL
),
rattachements AS (
    SELECT p.id_csp, p.poids, l.nb_kw_jour
    FROM personnes p
        JOIN logements l
            ON l.source = p.source
            AND REPLACE(p.adr[1], ' ', '') = l.n
            AND RIGHT(' ' || TRIM(p.adr[2]), LENGTH(l.rue) + 1) = ' ' || l.rue
)
SELECT s.id_csp,
    SUM(r.nb_kw_jour * 365 * r.poids) / SUM(r.poids) AS conso_moyenne_annuelle,
    s.salaire_moyen
FROM rattachements r
    JOIN nettoyage.s3_csp s ON s.id_csp = r.id_csp
GROUP BY s.id_csp,
    s.salaire_moyen;
ALTER TABLE cible_nettoyee.consommation_csp ADD PRIMARY KEY (id_csp);
