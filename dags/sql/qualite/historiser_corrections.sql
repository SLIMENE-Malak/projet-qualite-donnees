-- Journal des corrections d'une exécution, lu dans les colonnes de traçabilité des tables
-- nettoyées. Exécuté une fois, après tous les nettoyages. Une relance remplace le journal
-- de la même exécution.
{% include 'qualite/_contexte.sql' %}

DELETE FROM qualite.correction WHERE id_execution = current_setting('qualite.id_execution');

INSERT INTO qualite.correction
    (id_execution, facteur, objet, identifiant, action, valeur_avant, valeur_apres, methode)
SELECT current_setting('qualite.id_execution'), c.*
FROM (
{% for s in ['s1', 's2'] %}
    -- Conformité
    SELECT 'conformite' AS facteur, '{{ s }}.consommation.code_postal' AS objet, id_adr AS identifiant,
        'corrige' AS action, code_postal_origine AS valeur_avant,
        CASE WHEN NOT code_postal_impute THEN code_postal END AS valeur_apres,
        code_postal_correction AS methode
    FROM nettoyage.{{ s }}_consommation WHERE code_postal_corrige
    UNION ALL
    SELECT 'conformite', '{{ s }}.population.adresse', id_personne, 'corrige',
        adresse_origine, adresse, 'format unique "N rue, CP Ville"'
    FROM nettoyage.{{ s }}_population WHERE adresse_normalisee
    UNION ALL
    -- Complétude
    SELECT 'completude', '{{ s }}.consommation.code_postal', id_adr, 'estime',
        NULL, code_postal, code_postal_methode
    FROM nettoyage.{{ s }}_consommation WHERE code_postal_impute
    UNION ALL
    SELECT 'completude', '{{ s }}.consommation.nb_kw_jour', id_adr, 'estime',
        NULL, ROUND(nb_kw_jour, 2)::TEXT, nb_kw_jour_methode
    FROM nettoyage.{{ s }}_consommation WHERE nb_kw_jour_impute
    UNION ALL
    SELECT 'completude', '{{ s }}.population.adresse', id_personne, 'signale',
        NULL, NULL, 'adresse inconnue, non déductible'
    FROM nettoyage.{{ s }}_population WHERE statut_adresse = 'inconnue'
    UNION ALL
    SELECT 'completude', '{{ s }}.population.csp', id_personne, 'signale',
        csp, NULL, 'CSP hors référentiel, aucune catégorie attribuée'
    FROM nettoyage.{{ s }}_population WHERE statut_csp = 'non_classable'
    UNION ALL
    -- Cohérence
    SELECT 'coherence', '{{ s }}.consommation.nb_kw_jour', id_adr, 'ecarte',
        ROUND(nb_kw_jour_quarantaine, 2)::TEXT, NULL, 'quarantaine : consommation au-delà du seuil'
    FROM nettoyage.{{ s }}_consommation WHERE coherence_quarantaine
    UNION ALL
    -- Doublons
    SELECT 'doublons', '{{ s }}.population', id_personne,
        CASE WHEN statut_doublon = 'doublon_probable' THEN 'signale' ELSE 'fusionne' END,
        'poids 1', 'poids ' || poids || ', personne ' || id_personne_unifie, regle_doublon
    FROM nettoyage.{{ s }}_population WHERE statut_doublon <> 'unique'
    UNION ALL
{% endfor %}
    SELECT 'completude', 's3.csp.salaire_moyen', id_csp, 'estime',
        NULL, salaire_moyen::TEXT, salaire_moyen_methode
    FROM nettoyage.s3_csp WHERE salaire_moyen_impute
    UNION ALL
    SELECT 'heterogeneite', 's1.consommation.nb_kw_jour', n.id_adr, 'converti',
        ROUND(s.nb_kw_jour, 2) || ' W/j', ROUND(n.nb_kw_jour, 4) || ' kW/j', 'x 0,001'
    FROM nettoyage.s1_consommation n JOIN s1.consommation s USING (id_adr)
    WHERE n.nb_kw_jour_harmonise AND s.nb_kw_jour IS NOT NULL
    UNION ALL
    SELECT 'coherence', 'population x consommation x csp', ville || ' ' || id_enregistrement, 'signale',
        valeur_initiale, NULL, regle_appliquee
    FROM qualite.anomalies_coherence_suivi WHERE statut = 'EN_ATTENTE_VALIDATION'
    UNION ALL
    SELECT 'doublons', 's4.iris (id_rue, id_ville)', id_rue || ', ' || id_ville || ', ' || id_iris, 'signale',
        NULL, NULL, 'rue rattachée à plusieurs IRIS, conservée dans chacun'
    FROM nettoyage.s4_iris WHERE statut_cle = 'cle_ambigue'
) c
RETURNING facteur, objet, identifiant, action, valeur_avant, valeur_apres, methode;
