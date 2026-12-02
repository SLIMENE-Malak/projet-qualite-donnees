from datetime import datetime
import json

from airflow.sdk import dag, task
from airflow.providers.postgres.hooks.postgres import PostgresHook
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator

from commun import doublons as regle_doublons


# ============================================================
# AUDIT DES DOUBLONS
# ============================================================
# 1. Personnes : doublons entre Paris et Evry, et dans une même ville.
#    La règle de décision est dans dags/commun/doublons.py, partagée avec
#    nettoyage_doublons : l'audit et le nettoyage annoncent les mêmes paires.
# 2. IRIS : doublons de la clé (id_rue, id_ville).
# Les paires détectées sont conservées dans qualite.audit_doublons_paires.

CONN_ID = "postgres_projet"


@dag(
    dag_id="audit_doublons",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["audit", "doublons"],
)
def audit_doublons():

    # ========================================================
    # 1. DOUBLONS DE PERSONNES
    # ========================================================

    @task(multiple_outputs=True)
    def detecter_doublons_personnes():
        hook = PostgresHook(postgres_conn_id=CONN_ID)

        personnes, doublons = regle_doublons.detecter_doublons(
            hook, "s1.population", "s2.population"
        )
        metriques = regle_doublons.calculer_metriques(personnes, doublons)

        regle_doublons.enregistrer_paires(hook, "qualite.audit_doublons_paires", doublons)
        regle_doublons.journaliser(doublons, metriques)

        return metriques

    metriques = detecter_doublons_personnes()

    historiser_personnes = SQLExecuteQueryOperator(
        task_id="enregistrer_historique",
        conn_id=CONN_ID,
        sql="qualite/historiser_doublons.sql",
        # requête paramétrée : une commande à la fois (contexte, puis mesures)
        split_statements=True,
        parameters={
            "taux_redondance": metriques["taux_redondance"],
            "taux_unicite": metriques["taux_unicite"],
            "nb_doublons_certains": metriques["nb_doublons_certains"],
            "nb_doublons_probables": metriques["nb_doublons_probables"],
            "nb_enregistrements": metriques["nb_enregistrements"],
            "parametres": json.dumps({
                "seuil_identite": regle_doublons.SEUIL_IDENTITE,
                "seuil_adresse": regle_doublons.SEUIL_ADRESSE,
                "modele_adresse": regle_doublons.MODELE_ADRESSE,
            }),
        },
    )

    # ========================================================
    # 2. DOUBLONS DE CLE DANS IRIS
    # ========================================================

    SQLExecuteQueryOperator(
        task_id="doublons_cle_iris",
        conn_id=CONN_ID,
        sql="qualite/historiser_doublons_iris.sql",
        params={"table": "s4.iris"},
        show_return_value_in_logs=True,
    )

    metriques >> historiser_personnes


audit_doublons()
