-- Audit de conformité des sources (valeurs transmises par XCom).
{% include 'qualite/_contexte.sql' %}

{% set mesures_cp = ti.xcom_pull(task_ids='taux_conformite_cp') %}
{% set mesures_adresse = ti.xcom_pull(task_ids='taux_conformite_adresse') %}
INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite)
VALUES
{% for m in mesures_cp %}
    ('conformite', '{{ m["source"] | lower }}.consommation.code_postal', 'taux_conformite_cp', 'brut',
        {{ m["taux_conformite_cp"] if m["taux_conformite_cp"] is not none else 'NULL' }}, {{ m["nb_conformes"] }}, {{ m["nb_evalues"] }}, '%'),
{% endfor %}
{% for m in mesures_adresse %}
    ('conformite', '{{ m["source"] | lower }}.population.adresse', 'taux_conformite_adresse', 'brut',
        {{ m["taux_conformite_adresse"] if m["taux_conformite_adresse"] is not none else 'NULL' }}, {{ m["nb_conformes"] }}, {{ m["nb_evalues"] }}, '%'),
    ('conformite', '{{ m["source"] | lower }}.population.adresse', 'taux_adresse_complete', 'brut',
        {{ m["taux_adresse_complete"] if m["taux_adresse_complete"] is not none else 'NULL' }}, {{ m["nb_completes"] }}, {{ m["nb_evalues"] }}, '%'){% if not loop.last %},{% endif %}

{% endfor %}
{% include 'qualite/_sans_doublon.sql' %};
