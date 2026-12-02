from datetime import datetime

from airflow.sdk import dag

from commun.metamodele import declencher, marquer_echec, requete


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

    # 1. Métamodèle prêt, exécution ouverte, sources à jour et identifiées
    ouvrir_execution = requete("ouvrir_execution", "qualite/ouvrir_execution.sql")
    version_sources = requete(
        "enregistrer_version_sources", "qualite/enregistrer_version_sources.sql"
    )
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
    mesurer_completude_finale = requete(
        "mesurer_completude_finale",
        "nettoyage/historiser_completude_nettoyee.sql",
        params={"etape": "final"},
        show_return_value_in_logs=True,
    )
    mesurer_ratio_final = requete(
        "mesurer_ratio_final",
        "nettoyage/historiser_ratio_final.sql",
        show_return_value_in_logs=True,
    )

    # Journal de toutes les corrections de cette exécution
    enregistrer_corrections = requete(
        "enregistrer_corrections",
        "qualite/historiser_corrections.sql",
        show_return_value_in_logs=True,
    )

    # 4. Cibles : calculées sur les sources (référence "avant") puis
    #    recalculées sur les tables nettoyées ("après"), et comparées
    calculer_cibles = declencher("calculer_cibles", "calcul_cibles")
    calculer_cibles_nettoyees = declencher(
        "calculer_cibles_nettoyees", "calcul_cibles_nettoyees"
    )

    # 5. Clôture de l'exécution, puis bilan avant / après de tous les facteurs
    cloturer_execution = requete("cloturer_execution", "qualite/cloturer_execution.sql")
    consulter_avant_apres = requete(
        "consulter_avant_apres",
        "qualite/consulter_avant_apres.sql",
        show_return_value_in_logs=True,
    )

    # Orchestration
    initialiser_historique >> ouvrir_execution >> charger_sources >> version_sources
    version_sources >> [initialiser_nettoyage, calculer_cibles]

    precedent = initialiser_nettoyage
    for etape in nettoyages:
        precedent >> etape
        precedent = etape

    mesures_finales = [
        mesurer_completude_finale,
        mesurer_ratio_final,
        enregistrer_corrections,
    ]
    precedent >> mesures_finales
    (
        mesures_finales + [calculer_cibles]
        >> calculer_cibles_nettoyees
        >> cloturer_execution
        >> consulter_avant_apres
    )


pipeline_amelioration()
