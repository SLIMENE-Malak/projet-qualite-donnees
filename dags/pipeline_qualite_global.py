from datetime import datetime

from airflow.sdk import TaskGroup, dag

from commun.metamodele import declencher, marquer_echec, requete


# ============================================================
# PIPELINE DE DETECTION
# ============================================================
# Distincte de la pipeline d'amélioration. Quatre blocs :
#
#   préparation -> audit des 5 facteurs (en parallèle) -> clôture
#               -> audit des données calculées        ->
#
# Les audits ne font que lire les sources. Chaque mesure est rattachée à
# l'exécution ouverte ici (métamodèle : voir qualite/creation_metamodele.sql).


@dag(
    dag_id="pipeline_qualite_global",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["qualite", "global"],
    on_failure_callback=marquer_echec,
)
def pipeline_qualite_global():

    with TaskGroup(
        "preparation", group_display_name="Préparation", prefix_group_id=False
    ) as preparation:
        (
            requete("ouvrir_execution", "qualite/ouvrir_execution.sql")
            >> declencher("charger_sources", "chargement_sources")
            >> requete(
                "enregistrer_version_sources",
                "qualite/enregistrer_version_sources.sql",
            )
        )

    with TaskGroup(
        "audit_facteurs",
        group_display_name="Audit des 5 facteurs",
        prefix_group_id=False,
    ) as audit_facteurs:
        declencher("auditer_conformite", "audit_conformite")
        declencher("auditer_completude", "audit_completude")
        declencher("auditer_heterogeneite", "audit_heterogeneite")
        declencher("auditer_coherence", "audit_coherence")
        declencher("auditer_doublons", "audit_doublons")

    with TaskGroup(
        "audit_donnees_calculees",
        group_display_name="Audit des données calculées",
        prefix_group_id=False,
    ) as audit_donnees_calculees:
        (
            declencher("calculer_cibles", "calcul_cibles")
            >> declencher("auditer_cibles", "audit_cibles")
        )

    cloture = requete("cloturer_execution", "qualite/cloturer_execution.sql")

    preparation >> [audit_facteurs, audit_donnees_calculees] >> cloture


pipeline_qualite_global()
