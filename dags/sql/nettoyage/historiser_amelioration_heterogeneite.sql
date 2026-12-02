-- ============================================================
-- Insertion des indicateurs d'amélioration de l'hétérogénéité d'échelle
-- dans qualite.historique_qualite
-- ============================================================

INSERT INTO qualite.historique_qualite
    (
        facteur,
        objet,
        metrique,
        valeur,
        unite
    )
VALUES
    (
        'heterogeneite',
        's1.consommation.nb_kw_jour <-> s2.consommation.nb_kw_jour',
        'ratio_echelle_avant_harmonisation',
        %(ratio_avant)s,
        'ratio'
    ),
    (
        'heterogeneite',
        's1.consommation.nb_kw_jour <-> s2.consommation.nb_kw_jour',
        'ratio_echelle_apres_harmonisation',
        %(ratio_apres)s,
        'ratio'
    ),
    (
        'heterogeneite',
        's1.consommation.nb_kw_jour <-> s2.consommation.nb_kw_jour',
        'taux_harmonisation_echelle',
        %(taux_harmonisation)s,
        '%%'
    ),
    (
        'heterogeneite',
        's1.consommation.nb_kw_jour <-> s2.consommation.nb_kw_jour',
        'nb_lignes_harmonisees',
        %(nb_lignes_converties)s,
        'lignes'
    );
