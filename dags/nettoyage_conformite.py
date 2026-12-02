from datetime import datetime

from airflow.sdk import dag
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator


# ============================================================
# AMELIORATION DE LA CONFORMITE
# ============================================================
# Travaille sur les tables du schéma nettoyage, créées par le DAG
# initialisation_nettoyage (les sources s1..s4 ne sont jamais modifiées).
# Premier nettoyage de la pipeline d'amélioration : il passe avant la
# complétude, qui déduit de la même rue les codes postaux laissés vides ici.
#   * Code postal : correction par la forme (caractères non numériques et
#     chiffres en trop retirés), NULL si le résultat reste non conforme.
#   * Adresse : format unique "N rue, CP Ville", composants dans des colonnes
#     séparées (adresse_numero, adresse_rue...). Le code postal de Paris vient
#     du logement correspondant : les adresses passent après les codes postaux.
# Le DAG est idempotent : il peut être relancé seul sans cumuler de corrections.

CONN_ID = "postgres_projet"


@dag(
    dag_id="nettoyage_conformite",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["nettoyage", "conformite"],
)
def nettoyage_conformite():

    # ========================================================
    # 0. HISTORIQUE (création si absent)
    # ========================================================

    preparer_historique = SQLExecuteQueryOperator(
        task_id="preparer_historique",
        conn_id=CONN_ID,
        sql="qualite/creation_historique_qualite.sql",
    )

    # ========================================================
    # 1. CONSOMMATION : code postal
    # ========================================================

    cp_paris = SQLExecuteQueryOperator(
        task_id="conformite_cp_paris",
        conn_id=CONN_ID,
        sql="nettoyage/conformite_cp.sql",
        params={"table": "nettoyage.s1_consommation", "prefixe": "75"},
    )

    cp_evry = SQLExecuteQueryOperator(
        task_id="conformite_cp_evry",
        conn_id=CONN_ID,
        sql="nettoyage/conformite_cp.sql",
        params={"table": "nettoyage.s2_consommation", "prefixe": "91"},
    )

    # ========================================================
    # 2. POPULATION : adresse
    # ========================================================

    adresse_paris = SQLExecuteQueryOperator(
        task_id="conformite_adresse_paris",
        conn_id=CONN_ID,
        sql="nettoyage/conformite_adresse.sql",
        params={
            "table": "nettoyage.s1_population",
            "table_consommation": "nettoyage.s1_consommation",
        },
    )

    adresse_evry = SQLExecuteQueryOperator(
        task_id="conformite_adresse_evry",
        conn_id=CONN_ID,
        sql="nettoyage/conformite_adresse.sql",
        params={
            "table": "nettoyage.s2_population",
            "table_consommation": "nettoyage.s2_consommation",
        },
    )

    # ========================================================
    # 3. HISTORISATION : conformité après nettoyage
    # ========================================================

    historiser = SQLExecuteQueryOperator(
        task_id="historiser_conformite_nettoyee",
        conn_id=CONN_ID,
        sql="nettoyage/historiser_conformite_nettoyee.sql",
        show_return_value_in_logs=True,
    )

    # ========================================================
    # 4. LISTE DES CORRECTIONS (vérification, démonstration)
    # ========================================================

    lister = SQLExecuteQueryOperator(
        task_id="lister_corrections",
        conn_id=CONN_ID,
        sql="nettoyage/lister_corrections_conformite.sql",
        show_return_value_in_logs=True,
    )

    cp_paris >> adresse_paris
    cp_evry >> adresse_evry

    [preparer_historique, adresse_paris, adresse_evry] >> historiser >> lister


nettoyage_conformite()
