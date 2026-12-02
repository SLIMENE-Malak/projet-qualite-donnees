from datetime import datetime

from airflow.sdk import dag

from commun.metamodele import declencher, marquer_echec, requete


# ============================================================
# PIPELINE DE DETECTION
# ============================================================
# Distincte de la pipeline d'amélioration. Les audits ne font que lire les
# sources : ils s'exécutent en parallèle. Chaque mesure est rattachée à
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

    # 1. Métamodèle prêt, exécution ouverte, sources chargées et identifiées
    initialiser_historique = declencher(
        "initialiser_historique", "creation_historique_qualite"
    )
    ouvrir_execution = requete("ouvrir_execution", "qualite/ouvrir_execution.sql")
    charger_sources = declencher("charger_sources", "chargement_sources")
    version_sources = requete(
        "enregistrer_version_sources", "qualite/enregistrer_version_sources.sql"
    )

    # 2. Audits des sources, un par facteur
    audits = [
        declencher("auditer_completude", "audit_completude"),
        declencher("auditer_conformite", "audit_conformite"),
        declencher("auditer_doublons", "audit_doublons"),
        declencher("auditer_heterogeneite", "audit_heterogeneite"),
        declencher("auditer_coherence", "audit_coherence"),
    ]

    # 3. Données calculées : cibles, puis leur audit
    calculer_cibles = declencher("calculer_cibles", "calcul_cibles")
    auditer_cibles = declencher("auditer_cibles", "audit_cibles")

    # 4. Clôture de l'exécution et consultation des mesures
    cloturer_execution = requete("cloturer_execution", "qualite/cloturer_execution.sql")
    consulter_historique = requete(
        "consulter_historique_global",
        "qualite/consulter_historique_qualite.sql",
        show_return_value_in_logs=True,
    )

    initialiser_historique >> ouvrir_execution >> charger_sources >> version_sources
    version_sources >> audits
    version_sources >> calculer_cibles >> auditer_cibles
    audits + [auditer_cibles] >> cloturer_execution >> consulter_historique


pipeline_qualite_global()
