from datetime import datetime
import logging

from airflow.sdk import dag, task
from airflow.providers.postgres.hooks.postgres import PostgresHook
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator


# ============================================================
# FICHIERS SQL DU PROCESSUS
# ============================================================

FICHIER_SQL_INIT = "nettoyage/creation_tables_remediation_heterogeneite.sql"
FICHIER_SQL_HARMONISATION = "nettoyage/harmonisation_echelle_paris.sql"
FICHIER_SQL_VALIDATION = "/opt/airflow/dags/sql/nettoyage/validation_echelle_harmonisee.sql"
FICHIER_SQL_HISTORISATION = "nettoyage/historiser_amelioration_heterogeneite.sql"


# ============================================================
# DAG : AMELIORATION DE L'HETEROGENEITE D'ECHELLE
# Facteur 3 : Hétérogénéité d'échelle (Consommation Paris vs Évry)
# ============================================================

@dag(
    dag_id="nettoyage_heterogeneite",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=[
        "nettoyage",
        "remediation",
        "heterogeneite"
    ],
)
def nettoyage_heterogeneite():

    # --------------------------------------------------------
    # 1. INITIALISATION DES TABLES DE REMEDIATION
    # --------------------------------------------------------
    initialiser_tables = SQLExecuteQueryOperator(
        task_id="initialiser_tables_remediation",
        conn_id="postgres_projet",
        sql=FICHIER_SQL_INIT,
    )

    # --------------------------------------------------------
    # 2. CONVERSION ET HARMONISATION D'ECHELLE (x 10^-3)
    # --------------------------------------------------------
    harmoniser_paris = SQLExecuteQueryOperator(
        task_id="harmoniser_echelle_paris",
        conn_id="postgres_projet",
        sql=FICHIER_SQL_HARMONISATION,
    )

    # --------------------------------------------------------
    # 3. VALIDATION POST-CONVERSION ET MESURE DU PROGRES
    # --------------------------------------------------------
    @task(task_id="valider_harmonisation_echelle", multiple_outputs=True)
    def valider_harmonisation():
        """
        Vérifie l'alignement des échelles entre Paris et Évry
        après conversion par multiplication par 10^-3.
        Calcule les ratios avant/après et consigne la preuve de validation.
        """
        logging.info("========== DEBUT VALIDATION DE L'HARMONISATION D'ECHELLE ==========")

        hook = PostgresHook(postgres_conn_id="postgres_projet")

        with open(FICHIER_SQL_VALIDATION, "r", encoding="utf-8") as f:
            query = f.read()

        df = hook.get_df(query)

        if len(df) == 0:
            raise ValueError("Erreur lors de la validation : résultat vide.")

        ligne = df.iloc[0]

        moyenne_paris_avant = float(ligne["moyenne_paris_avant"])
        moyenne_paris_apres = float(ligne["moyenne_paris_apres"])
        moyenne_evry = float(ligne["moyenne_evry"])
        ratio_avant = float(ligne["ratio_avant"])
        ratio_apres = float(ligne["ratio_apres"])
        nb_lignes_converties = int(ligne["nb_lignes_converties"])
        taux_harmonisation = float(ligne["taux_harmonisation"])
        est_conforme = bool(ligne["est_conforme"])
        statut = "HARMONISE" if est_conforme else "ECART_RESIDUEL"

        logging.info("Nombre de lignes converties à Paris : %s", nb_lignes_converties)
        logging.info("Moyenne Paris AVANT (Watts/j) : %.2f W/j", moyenne_paris_avant)
        logging.info("Moyenne Paris APRES (kW/j)    : %.2f kW/j (facteur 10^-3)", moyenne_paris_apres)
        logging.info("Moyenne Évry de référence    : %.2f kW/j", moyenne_evry)
        logging.info("Ratio d'échelle AVANT         : %.4f", ratio_avant)
        logging.info("Ratio d'échelle APRES         : %.4f (attendu entre 0,5 et 2)", ratio_apres)
        logging.info("Taux d'harmonisation          : %.2f %%", taux_harmonisation)
        logging.info("Statut du contrôle            : %s", statut)

        # Enregistrement dans le journal de suivi de remédiation
        with hook.get_conn() as conn:
            with conn.cursor() as cur:
                cur.execute("""
                    INSERT INTO qualite.remediation_heterogeneite_suivi (
                        table_source,
                        colonne,
                        unite_initiale,
                        unite_cible,
                        facteur_conversion,
                        nb_lignes_converties,
                        moyenne_avant_paris,
                        moyenne_apres_paris,
                        ratio_avant,
                        ratio_apres,
                        statut
                    )
                    VALUES (
                        's1.consommation',
                        'nb_kw_jour',
                        'W/j',
                        'kW/j',
                        0.001,
                        %s,
                        %s,
                        %s,
                        %s,
                        %s,
                        %s
                    );
                """, (
                    nb_lignes_converties,
                    moyenne_paris_avant,
                    moyenne_paris_apres,
                    ratio_avant,
                    ratio_apres,
                    statut,
                ))
            conn.commit()

        # L'écart est journalisé, puis la pipeline s'arrête : les cibles ne doivent
        # pas être calculées avec des unités différentes.
        if not est_conforme:
            raise ValueError(
                f"Unités non harmonisées : ratio {ratio_apres} hors de l'intervalle 0,5 - 2."
            )

        return {
            "moyenne_paris_avant": moyenne_paris_avant,
            "moyenne_paris_apres": moyenne_paris_apres,
            "moyenne_evry": moyenne_evry,
            "ratio_avant": ratio_avant,
            "ratio_apres": ratio_apres,
            "nb_lignes_converties": nb_lignes_converties,
            "taux_harmonisation": taux_harmonisation,
        }

    resultats_validation = valider_harmonisation()

    # --------------------------------------------------------
    # 4. HISTORISATION DES RESULTATS DANS LE METAMODELE QUALITE
    # --------------------------------------------------------
    enregistrer_historique = SQLExecuteQueryOperator(
        task_id="enregistrer_historique_amelioration",
        conn_id="postgres_projet",
        sql=FICHIER_SQL_HISTORISATION,
        # requête paramétrée : une commande à la fois (contexte, puis mesures)
        split_statements=True,
        parameters={
            "moyenne_paris_avant": resultats_validation["moyenne_paris_avant"],
            "moyenne_paris_apres": resultats_validation["moyenne_paris_apres"],
            "moyenne_evry": resultats_validation["moyenne_evry"],
            "ratio_avant": resultats_validation["ratio_avant"],
            "ratio_apres": resultats_validation["ratio_apres"],
            "nb_lignes_converties": resultats_validation["nb_lignes_converties"],
            "taux_harmonisation": resultats_validation["taux_harmonisation"],
        },
    )

    initialiser_tables >> harmoniser_paris >> resultats_validation >> enregistrer_historique


nettoyage_heterogeneite()

