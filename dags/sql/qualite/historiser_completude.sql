-- Audit de complétude des sources (valeurs transmises par XCom).
{% include 'qualite/_contexte.sql' %}

{% set mesures =
    ti.xcom_pull(task_ids='taux_completude_population')
    + ti.xcom_pull(task_ids='taux_completude_consommation')
    + ti.xcom_pull(task_ids='taux_completude_csp')
    + ti.xcom_pull(task_ids='taux_completude_iris')
%}
INSERT INTO qualite.historique_qualite
    (facteur, objet, metrique, etape, valeur, numerateur, denominateur, unite)
VALUES
{% for m in mesures %}
    ('completude', '{{ m["table_auditee"] }}.{{ m["colonne"] }}', 'taux_completude', 'brut',
        {{ m["taux_completude"] if m["taux_completude"] is not none else 'NULL' }}, {{ m["numerateur"] }}, {{ m["denominateur"] }}, '%'){% if not loop.last %},{% endif %}

{% endfor %}
{% include 'qualite/_sans_doublon.sql' %};
