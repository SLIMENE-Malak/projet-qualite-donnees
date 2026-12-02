from datetime import datetime

from airflow.sdk import dag
from airflow.providers.standard.operators.trigger_dagrun import (
    TriggerDagRunOperator,
)
from airflow.providers.common.sql.operators.sql import (
    SQLExecuteQueryOperator,
)


# ============================================================
# PIPELINE D'AMELIORATION DE LA QUALITE
# ============================================================
# Pipeline distincte de la pipeline de détection (pipeline_qualite_global).
# Les sources s1..s4 ne sont jamais modifiées : les corrections sont faites
# sur les copies du schéma nettoyage, facteur par facteur, dans cet ordre :
#
#   initialisation -> conformité -> complétude -> hétérogénéité
#                  -> cohérence -> doublons -> cibles nettoyées
#
# L'ordre compte : la complétude déduit les codes postaux que la conformité
# a vidés, l'hétérogénéité convertit aussi les valeurs imputées, etc.
# Chaque nettoyage historise ses mesures "après" dans qualite.historique_qualite.
#
# Facteurs branchés : conformité, complétude, hétérogénéité, cohérence, doublons.
# Pour ajouter un facteur, créer sa tâche sur le même modèle et l'insérer
# à sa place dans la chaîne "nettoyages" ci-dessous.


def declencher(task_id, dag_id):
    return TriggerDagRunOperator(
        task_id=task_id,
        trigger_dag_id=dag_id,
        wait_for_completion=True,
        poke_interval=5,
        deferrable=True,
    )


@dag(
    dag_id="pipeline_amelioration",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["qualite", "amelioration"],
)
def pipeline_amelioration():

    # 1. Sources à jour et historique prêt
    charger_sources = declencher("charger_sources", "chargement_sources")
    initialiser_historique = declencher(
        "initialiser_historique", "creation_historique_qualite"
    )

    # 2. Copie des sources dans le schéma nettoyage
    initialiser_nettoyage = declencher(
        "initialiser_nettoyage", "initialisation_nettoyage"
    )

    # 3. Nettoyages, dans l'ordre
    nettoyer_conformite = declencher("nettoyer_conformite", "nettoyage_conformite")
    nettoyer_completude = declencher("nettoyer_completude", "nettoyage_completude")
    nettoyer_heterogeneite = declencher(
        "nettoyer_heterogeneite", "nettoyage_heterogeneite"
    )
    nettoyer_coherence = declencher("nettoyer_coherence", "nettoyage_coherence")
    nettoyer_doublons = declencher("nettoyer_doublons", "nettoyage_doublons")

    nettoyages = [
        nettoyer_conformite,
        nettoyer_completude,
        nettoyer_heterogeneite,
        nettoyer_coherence,
        nettoyer_doublons,
    ]

    # Mesure finale : la cohérence vide les valeurs mises en quarantaine après la
    # mesure faite par nettoyage_completude. On remesure donc l'état réel final.
    mesurer_completude_finale = SQLExecuteQueryOperator(
        task_id="mesurer_completude_finale",
        conn_id="postgres_projet",
        sql="nettoyage/historiser_completude_nettoyee.sql",
        show_return_value_in_logs=True,
    )

    # 4. Cibles : calculées sur les sources (référence "avant") puis
    #    recalculées sur les tables nettoyées ("après"), et comparées
    calculer_cibles = declencher("calculer_cibles", "calcul_cibles")
    calculer_cibles_nettoyees = declencher(
        "calculer_cibles_nettoyees", "calcul_cibles_nettoyees"
    )

    # 5. Consultation de l'historique (avant / après)
    consulter_historique = SQLExecuteQueryOperator(
        task_id="consulter_historique",
        conn_id="postgres_projet",
        sql="qualite/consulter_historique_qualite.sql",
        show_return_value_in_logs=True,
    )

    # Orchestration
    charger_sources >> initialiser_historique >> initialiser_nettoyage
    charger_sources >> calculer_cibles

    precedent = initialiser_nettoyage
    for etape in nettoyages:
        precedent >> etape
        precedent = etape

    precedent >> mesurer_completude_finale
    (
        [mesurer_completude_finale, calculer_cibles]
        >> calculer_cibles_nettoyees
        >> consulter_historique
    )


pipeline_amelioration()
