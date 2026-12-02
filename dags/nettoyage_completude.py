from datetime import datetime

from airflow.sdk import dag
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator


# ============================================================
# AMELIORATION DE LA COMPLETUDE
# ============================================================
# Travaille sur les tables du schéma nettoyage, créées par le DAG
# initialisation_nettoyage (les sources s1..s4 ne sont jamais modifiées).
# Dans la pipeline d'amélioration, ce DAG s'exécute après le nettoyage de
# conformité : les codes postaux invalides qu'il a vidés sont complétés ici.
# Le DAG est idempotent : il peut être relancé seul sans cumuler d'imputations.

CONN_ID = "postgres_projet"


@dag(
    dag_id="nettoyage_completude",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["nettoyage", "completude"],
)
def nettoyage_completude():

    # ========================================================
    # 0. HISTORIQUE (création si absent)
    # ========================================================

    preparer_historique = SQLExecuteQueryOperator(
        task_id="preparer_historique",
        conn_id=CONN_ID,
        sql="qualite/creation_historique_qualite.sql",
    )

    # ========================================================
    # 1. POPULATION : statut de l'adresse, CSP traduite
    # ========================================================

    population_paris = SQLExecuteQueryOperator(
        task_id="completude_population_paris",
        conn_id=CONN_ID,
        sql="nettoyage/completude_population.sql",
        params={"table": "nettoyage.s1_population", "codage_csp": "libelle"},
    )

    population_evry = SQLExecuteQueryOperator(
        task_id="completude_population_evry",
        conn_id=CONN_ID,
        sql="nettoyage/completude_population.sql",
        params={"table": "nettoyage.s2_population", "codage_csp": "code"},
    )

    # ========================================================
    # 2. CONSOMMATION : code postal (même rue), nb_kw_jour (médiane)
    # ========================================================

    consommation_paris = SQLExecuteQueryOperator(
        task_id="completude_consommation_paris",
        conn_id=CONN_ID,
        sql="nettoyage/completude_consommation.sql",
        params={"table": "nettoyage.s1_consommation"},
    )

    consommation_evry = SQLExecuteQueryOperator(
        task_id="completude_consommation_evry",
        conn_id=CONN_ID,
        sql="nettoyage/completude_consommation.sql",
        params={"table": "nettoyage.s2_consommation"},
    )

    # ========================================================
    # 3. CSP : salaire moyen estimé à partir des bornes
    # ========================================================

    csp = SQLExecuteQueryOperator(
        task_id="completude_csp",
        conn_id=CONN_ID,
        sql="nettoyage/completude_csp.sql",
    )

    # ========================================================
    # 4. HISTORISATION : complétude après nettoyage + taux d'imputation
    # ========================================================

    historiser = SQLExecuteQueryOperator(
        task_id="historiser_completude_nettoyee",
        conn_id=CONN_ID,
        sql="nettoyage/historiser_completude_nettoyee.sql",
        params={"etape": "nettoye"},
        show_return_value_in_logs=True,
    )

    # ========================================================
    # 5. LISTE DES CORRECTIONS (vérification, démonstration)
    # ========================================================

    lister = SQLExecuteQueryOperator(
        task_id="lister_imputations",
        conn_id=CONN_ID,
        sql="nettoyage/lister_imputations_completude.sql",
        show_return_value_in_logs=True,
    )

    corrections = [
        population_paris,
        population_evry,
        consommation_paris,
        consommation_evry,
        csp,
    ]

    [preparer_historique] + corrections >> historiser >> lister


nettoyage_completude()
