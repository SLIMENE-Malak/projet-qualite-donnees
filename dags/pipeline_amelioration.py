from datetime import datetime

from airflow.sdk import TaskGroup, chain, dag

from commun.metamodele import declencher, marquer_echec, requete


# ============================================================
# PIPELINE D'AMELIORATION DE LA QUALITE
# ============================================================
# Pipeline distincte de la pipeline de détection (pipeline_qualite_global).
# Quatre blocs :
#
#   préparation -> nettoyage des 5 facteurs -> mesures et cibles -> clôture
#
# Les sources s1..s4 ne sont jamais modifiées : les corrections sont faites
# sur les copies du schéma nettoyage, facteur par facteur, dans cet ordre :
#
#   conformité -> complétude -> hétérogénéité -> cohérence -> doublons
#
# L'ordre compte : la complétude déduit les codes postaux que la conformité
# a vidés, l'hétérogénéité convertit aussi les valeurs imputées, etc.
# Chaque nettoyage historise ses mesures "après" dans qualite.historique_qualite.


@dag(
    dag_id="pipeline_amelioration",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["qualite", "amelioration"],
    on_failure_callback=marquer_echec,
)
def pipeline_amelioration():

    # 1. Exécution ouverte, sources chargées et identifiées, puis copiées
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
            >> declencher("initialiser_nettoyage", "initialisation_nettoyage")
        )

    # 2. Nettoyages, dans l'ordre (en ajouter un : l'insérer à sa place ici)
    with TaskGroup(
        "nettoyage_facteurs",
        group_display_name="Nettoyage des 5 facteurs",
        prefix_group_id=False,
    ) as nettoyage_facteurs:
        chain(
            declencher("nettoyer_conformite", "nettoyage_conformite"),
            declencher("nettoyer_completude", "nettoyage_completude"),
            declencher("nettoyer_heterogeneite", "nettoyage_heterogeneite"),
            declencher("nettoyer_coherence", "nettoyage_coherence"),
            declencher("nettoyer_doublons", "nettoyage_doublons"),
        )

    # 3. Mesures finales, journal des corrections, cibles avant / après
    with TaskGroup(
        "mesures_et_cibles",
        group_display_name="Mesures et cibles",
        prefix_group_id=False,
    ) as mesures_et_cibles:
        [
            # La cohérence vide les valeurs mises en quarantaine après la mesure
            # faite par nettoyage_completude : on remesure l'état réel final.
            requete(
                "mesurer_completude_finale",
                "nettoyage/historiser_completude_nettoyee.sql",
                params={"etape": "final"},
                show_return_value_in_logs=True,
            ),
            requete(
                "mesurer_ratio_final",
                "nettoyage/historiser_ratio_final.sql",
                show_return_value_in_logs=True,
            ),
            requete(
                "enregistrer_corrections",
                "qualite/historiser_corrections.sql",
                show_return_value_in_logs=True,
            ),
            # Référence "avant", calculée sur les sources
            declencher("calculer_cibles", "calcul_cibles"),
        ] >> declencher("calculer_cibles_nettoyees", "calcul_cibles_nettoyees")

    # 4. Clôture. Bilan avant / après : vue qualite.v_avant_apres
    cloture = requete("cloturer_execution", "qualite/cloturer_execution.sql")

    preparation >> nettoyage_facteurs >> mesures_et_cibles >> cloture


pipeline_amelioration()
