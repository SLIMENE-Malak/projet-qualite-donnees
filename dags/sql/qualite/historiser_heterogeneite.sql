-- Audit d'hétérogénéité des sources (valeurs transmises par XCom).
{% include 'qualite/_contexte.sql' %}

{% set m = ti.xcom_pull(task_ids='ratio_echelle_consommation')[0] %}
INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite)
VALUES ('heterogeneite', 's1.consommation.nb_kw_jour <-> s2.consommation.nb_kw_jour', 'ratio_echelle', 'brut',
    {{ m["ratio_echelle"] if m["ratio_echelle"] is not none else 'NULL' }},
    {{ m["moyenne_nb_kw_jour_s2"] if m["moyenne_nb_kw_jour_s2"] is not none else 'NULL' }}, {{ m["moyenne_nb_kw_jour_s1"] if m["moyenne_nb_kw_jour_s1"] is not none else 'NULL' }}, 'ratio')
{% include 'qualite/_sans_doublon.sql' %};
