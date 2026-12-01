from datetime import datetime

from airflow.sdk import dag, task
from airflow.providers.postgres.hooks.postgres import PostgresHook
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator

from commun import doublons as regle_doublons


# ============================================================
# ELIMINATION DES DOUBLONS
# ============================================================
# Travaille sur les tables du schéma nettoyage (DAG initialisation_nettoyage).
# 1. Détection : même règle que l'audit (dags/commun/doublons.py), appliquée
#    aux tables nettoyées ; paires écrites dans nettoyage.doublons_personne.
# 2. Elimination : identifiant unifié, statut et poids de chaque fiche
#    (une personne compte une seule fois). Aucune fiche n'est supprimée.
# 3. IRIS : doublons exacts supprimés, clés ambiguës signalées.
# Le DAG est idempotent : il recalcule tout à chaque exécution.

CONN_ID = "postgres_projet"


@dag(
    dag_id="nettoyage_doublons",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["nettoyage", "doublons"],
)
def nettoyage_doublons():

    # ========================================================
    # 0. HISTORIQUE (création si absent)
    # ========================================================

    preparer_historique = SQLExecuteQueryOperator(
        task_id="preparer_historique",
        conn_id=CONN_ID,
        sql="qualite/creation_historique_qualite.sql",
    )

    # ========================================================
    # 1. DETECTION SUR LES TABLES NETTOYEES
    # ========================================================

    @task
    def detecter_doublons_personnes():
        hook = PostgresHook(postgres_conn_id=CONN_ID)
        personnes, doublons = regle_doublons.detecter_doublons(
            hook, "nettoyage.s1_population", "nettoyage.s2_population"
        )
        regle_doublons.enregistrer_paires(hook, "nettoyage.doublons_personne", doublons)
        regle_doublons.journaliser(
            doublons, regle_doublons.calculer_metriques(personnes, doublons)
        )

    detection = detecter_doublons_personnes()

    # ========================================================
    # 2. ELIMINATION : identifiant unifié, statut, poids
    # ========================================================

    elimination = SQLExecuteQueryOperator(
        task_id="eliminer_doublons_personnes",
        conn_id=CONN_ID,
        sql="nettoyage/doublons_population.sql",
    )

    # ========================================================
    # 3. IRIS : doublons de clé
    # ========================================================

    iris = SQLExecuteQueryOperator(
        task_id="traiter_doublons_iris",
        conn_id=CONN_ID,
        sql="nettoyage/doublons_iris.sql",
    )

    # ========================================================
    # 4. HISTORISATION APRES NETTOYAGE
    # ========================================================

    historiser_personnes = SQLExecuteQueryOperator(
        task_id="historiser_doublons_nettoyes",
        conn_id=CONN_ID,
        sql="nettoyage/historiser_doublons_nettoyes.sql",
        show_return_value_in_logs=True,
    )

    historiser_iris = SQLExecuteQueryOperator(
        task_id="historiser_doublons_iris",
        conn_id=CONN_ID,
        sql="qualite/historiser_doublons_iris.sql",
        params={"table": "nettoyage.s4_iris"},
        show_return_value_in_logs=True,
    )

    # ========================================================
    # 5. LISTE DES FICHES CONCERNEES (vérification, démonstration)
    # ========================================================

    lister = SQLExecuteQueryOperator(
        task_id="lister_doublons",
        conn_id=CONN_ID,
        sql="nettoyage/lister_doublons.sql",
        show_return_value_in_logs=True,
    )

    detection >> elimination
    [preparer_historique, elimination] >> historiser_personnes
    [preparer_historique, iris] >> historiser_iris
    [historiser_personnes, historiser_iris] >> lister


nettoyage_doublons()
