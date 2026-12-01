from datetime import datetime

from airflow.sdk import dag
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator


# ============================================================
# AUDIT DES DONNEES CALCULEES (tables cibles)
# ============================================================
# Mesure les cibles calculées à partir des sources (schéma cible) :
# nombre de lignes, complétude des colonnes calculées, couverture des CSP.
# Le même script mesure les cibles nettoyées dans calcul_cibles_nettoyees,
# ce qui permet la comparaison avant / après dans qualite.historique_qualite.


@dag(
    dag_id="audit_cibles",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["audit", "cibles"],
)
def audit_cibles():

    SQLExecuteQueryOperator(
        task_id="historiser_cibles",
        conn_id="postgres_projet",
        sql="qualite/historiser_cibles.sql",
        params={"schema": "cible"},
        show_return_value_in_logs=True,
    )


audit_cibles()
