from datetime import datetime

from airflow.sdk import dag
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator


# ============================================================
# CALCUL DES CIBLES SUR LES DONNEES NETTOYEES
# ============================================================
# Recalcule les trois tables cibles à partir du schéma nettoyage, dans le
# schéma cible_nettoyee (les cibles calculées sur les sources restent dans
# cible). Dernière étape de la pipeline d'amélioration : il utilise les
# colonnes ajoutées par les nettoyages (id_csp, poids, valeurs imputées).
# Puis mesure les cibles nettoyées et les compare aux cibles d'origine.

CONN_ID = "postgres_projet"


@dag(
    dag_id="calcul_cibles_nettoyees",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["cibles", "nettoyage"],
)
def calcul_cibles_nettoyees():

    # ========================================================
    # 1. CALCUL DES TROIS CIBLES
    # ========================================================

    # Schéma créé une seule fois avant les calculs : trois CREATE SCHEMA
    # IF NOT EXISTS lancés en parallèle peuvent entrer en conflit.
    creer_schema = SQLExecuteQueryOperator(
        task_id="creer_schema",
        conn_id=CONN_ID,
        sql="CREATE SCHEMA IF NOT EXISTS cible_nettoyee;",
    )

    cibles = [
        SQLExecuteQueryOperator(
            task_id=f"calcul_{table}",
            conn_id=CONN_ID,
            sql=f"cibles_nettoyees/{table}.sql",
        )
        for table in [
            "consommation_iris_paris",
            "consommation_iris_evry",
            "consommation_csp",
        ]
    ]

    # ========================================================
    # 2. MESURE DES CIBLES NETTOYEES (historique)
    # ========================================================

    preparer_historique = SQLExecuteQueryOperator(
        task_id="preparer_historique",
        conn_id=CONN_ID,
        sql="qualite/creation_historique_qualite.sql",
    )

    historiser = SQLExecuteQueryOperator(
        task_id="historiser_cibles_nettoyees",
        conn_id=CONN_ID,
        sql="qualite/historiser_cibles.sql",
        params={"schema": "cible_nettoyee"},
        show_return_value_in_logs=True,
    )

    # ========================================================
    # 3. COMPARAISON AVANT / APRES
    # ========================================================

    comparer = SQLExecuteQueryOperator(
        task_id="comparer_avant_apres",
        conn_id=CONN_ID,
        sql="cibles_nettoyees/comparer_cibles.sql",
        show_return_value_in_logs=True,
    )

    creer_schema >> cibles
    [preparer_historique] + cibles >> historiser >> comparer


calcul_cibles_nettoyees()
