from datetime import datetime

from airflow.sdk import dag
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator


@dag(
    dag_id="initialisation_nettoyage",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["nettoyage", "initialisation"],
)
def initialisation_nettoyage():

    # Recopie s1..s4 dans le schéma nettoyage.
    # Point de départ commun de tous les DAGs nettoyage_<facteur>.
    SQLExecuteQueryOperator(
        task_id="copier_sources_dans_nettoyage",
        conn_id="postgres_projet",
        sql="nettoyage/initialisation_nettoyage.sql",
    )


initialisation_nettoyage()
