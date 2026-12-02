from datetime import datetime
import json
import logging

import pandas as pd
import numpy as np

from airflow.sdk import dag, task
from airflow.providers.postgres.hooks.postgres import PostgresHook
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator


# ============================================================
# PARAMETRES DU MODELE
# ============================================================

CONTAMINATION = 0.15
RANDOM_STATE = 42
FICHIER_SQL_EXTRACTION = "/opt/airflow/dags/sql/audit/coherence_inter_table.sql"


# ============================================================
# DAG : FACTEUR 3.5 — COHERENCE INTER-TABLE (ISOLATION FOREST)
# ============================================================

@dag(
    dag_id="audit_coherence",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=[
        "audit",
        "coherence"
    ],
)
def audit_coherence():

    @task(task_id="detecter_incoherences_isolation_forest", multiple_outputs=True)
    def detecter_incoherences():
        """
        Extrait les données inter-tables (Population, CSP, Consommation),
        entraîne un modèle non supervisé Isolation Forest pour détecter
        les combinaisons inhabituelles, et ajoute l'indicateur is_coherent.
        """

        from sklearn.ensemble import IsolationForest
        from sklearn.preprocessing import StandardScaler

        logging.info("========== DEBUT AUDIT COHERENCE INTER-TABLE ==========")

        # ====================================================
        # 1. EXTRACTION DES DONNEES
        # ====================================================

        hook = PostgresHook(postgres_conn_id="postgres_projet")

        with open(FICHIER_SQL_EXTRACTION, "r", encoding="utf-8") as f:
            requete_sql = f.read()

        df = hook.get_df(requete_sql)
        nombre_total = len(df)

        logging.info("Nombre total d'individus extraits par jointure : %s", nombre_total)

        if nombre_total == 0:
            logging.warning("Aucun enregistrement extrait.")
            return {
                "taux_coherence": 100.0,
                "taux_anomalies": 0.0,
                "nb_anomalies": 0,
                "nb_evaluables": 0,
            }

        # ====================================================
        # 2. TRAITEMENT DES VALEURS MANQUANTES
        # ====================================================

        # L'audit mesure les sources sans les corriger : une ligne incomplète (ex. salaire
        # moyen de la CSP 6) n'est pas évaluable. L'estimation du salaire est faite une
        # seule fois, par nettoyage_completude (nettoyage.s3_csp).
        df_traite = df.copy()

        # Lignes avec données exploitables pour l'algorithme
        mask_evaluable = (
            df_traite["id_csp"].notna()
            & df_traite["salaire_moyen"].notna()
            & df_traite["nb_kw_jour"].notna()
        )

        df_eval = df_traite[mask_evaluable].copy()
        nombre_evaluable = len(df_eval)

        logging.info(
            "Individus avec données complètes pour l'analyse : %s / %s",
            nombre_evaluable,
            nombre_total,
        )

        # ====================================================
        # 3. ISOLATION FOREST & DETECTION D'ANOMALIES
        # ====================================================

        # Encodage numérique des features pour le modèle :
        # - id_csp (catégoriel ordinal 1..6)
        # - salaire_moyen (numérique continu)
        # - nb_kw_jour (numérique continu en kWh/jour)
        df_eval["id_csp_num"] = df_eval["id_csp"].astype(float)
        features = ["id_csp_num", "salaire_moyen", "nb_kw_jour"]
        X = df_eval[features].values

        # Standardisation des échelles
        scaler = StandardScaler()
        X_scaled = scaler.fit_transform(X)

        # Modèle Isolation Forest
        modele = IsolationForest(
            contamination=CONTAMINATION,
            random_state=RANDOM_STATE
        )
        modele.fit(X_scaled)

        # Prédictions : 1 = inlier (cohérent), -1 = outlier (anomalie statistique)
        predictions = modele.predict(X_scaled)

        # Score d'anomalie continu (inversé pour que score élevé = plus atypique)
        scores_anomalie = -modele.score_samples(X_scaled)

        # Indicateur booléen demandé : is_coherent
        df_eval["score_anomalie"] = np.round(scores_anomalie, 4)
        df_eval["is_coherent"] = (predictions == 1)

        # ====================================================
        # 4. REINTEGRATION DES LIGNES NON EVALUABLES
        # ====================================================

        # Pour les lignes avec données manquantes, is_coherent = None
        df_traite["score_anomalie"] = None
        df_traite["is_coherent"] = None

        df_traite.update(df_eval[["score_anomalie", "is_coherent"]])

        # Conversion explicite du type booléen
        df_traite["is_coherent"] = df_traite["is_coherent"].astype(object)
        for idx in df_eval.index:
            df_traite.at[idx, "is_coherent"] = bool(df_eval.at[idx, "is_coherent"])

        # ====================================================
        # 5. ENREGISTREMENT DE LA TABLE DE DETAIL
        # ====================================================

        with hook.get_conn() as conn:
            with conn.cursor() as cur:
                cur.execute("""
                    CREATE TABLE IF NOT EXISTS qualite.audit_coherence_details (
                        id_personne TEXT,
                        nom TEXT,
                        prenom TEXT,
                        ville TEXT,
                        id_csp TEXT,
                        csp_libelle TEXT,
                        salaire_moyen NUMERIC,
                        nb_kw_jour NUMERIC,
                        score_anomalie NUMERIC,
                        is_coherent BOOLEAN,
                        date_audit TIMESTAMP DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
                    );
                    TRUNCATE TABLE qualite.audit_coherence_details;
                """)

                for _, row in df_traite.iterrows():
                    cur.execute("""
                        INSERT INTO qualite.audit_coherence_details (
                            id_personne,
                            nom,
                            prenom,
                            ville,
                            id_csp,
                            csp_libelle,
                            salaire_moyen,
                            nb_kw_jour,
                            score_anomalie,
                            is_coherent
                        )
                        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s);
                    """, (
                        row["id_personne"],
                        row["nom"],
                        row["prenom"],
                        row["ville"],
                        row["id_csp"] if pd.notna(row["id_csp"]) else None,
                        row["csp_libelle"] if pd.notna(row["csp_libelle"]) else None,
                        float(row["salaire_moyen"]) if pd.notna(row["salaire_moyen"]) else None,
                        float(row["nb_kw_jour"]) if pd.notna(row["nb_kw_jour"]) else None,
                        float(row["score_anomalie"]) if pd.notna(row["score_anomalie"]) else None,
                        row["is_coherent"] if row["is_coherent"] is not None and not pd.isna(row["is_coherent"]) else None,
                    ))
            conn.commit()

        # ====================================================
        # 6. CALCUL DES METRIQUES GLOBALES
        # ====================================================

        nb_coherents = int((df_eval["is_coherent"] == True).sum())
        nb_anomalies = int((df_eval["is_coherent"] == False).sum())

        taux_coherence = round((nb_coherents / nombre_evaluable) * 100.0, 2)
        taux_anomalies = round((nb_anomalies / nombre_evaluable) * 100.0, 2)

        logging.info("========== RESULTATS DE L'AUDIT DE COHERENCE ==========")
        logging.info("Nombre d'enregistrements évalués : %s", nombre_evaluable)
        logging.info("Nombre de combinaisons cohérentes (is_coherent = True) : %s", nb_coherents)
        logging.info("Nombre de combinaisons atypiques (is_coherent = False) : %s", nb_anomalies)
        logging.info("Taux de cohérence : %.2f %%", taux_coherence)
        logging.info("Taux d'anomalies statistiques : %.2f %%", taux_anomalies)

        logging.info("\n%s", df_eval[[
            "ville", "nom", "prenom", "id_csp", "salaire_moyen", "nb_kw_jour", "score_anomalie", "is_coherent"
        ]].to_string(index=False))

        return {
            "taux_coherence": float(taux_coherence),
            "taux_anomalies": float(taux_anomalies),
            "nb_anomalies": int(nb_anomalies),
            "nb_evaluables": int(nombre_evaluable),
        }

    resultats = detecter_incoherences()

    enregistrer_historique = SQLExecuteQueryOperator(
        task_id="enregistrer_historique_coherence",
        conn_id="postgres_projet",
        sql="qualite/historiser_coherence.sql",
        # requête paramétrée : une commande à la fois (contexte, puis mesures)
        split_statements=True,
        parameters={
            "nb_anomalies": resultats["nb_anomalies"],
            "nb_evaluables": resultats["nb_evaluables"],
            "parametres": json.dumps(
                {"contamination": CONTAMINATION, "random_state": RANDOM_STATE}
            ),
        },
    )

    resultats >> enregistrer_historique

    # ========================================================
    # REGLES INTER-TABLES (SQL) : les liens entre les tables existent-ils ?
    # Complete l'Isolation Forest, qui cherche les combinaisons atypiques.
    # ========================================================

    preparer_controles = SQLExecuteQueryOperator(
        task_id="preparer_controles",
        conn_id="postgres_projet",
        sql="qualite/creation_controles_coherence.sql",
    )

    controler_regles = SQLExecuteQueryOperator(
        task_id="controler_regles_coherence",
        conn_id="postgres_projet",
        sql="audit/regles_coherence.sql",
        params={"phase": "sources"},
        show_return_value_in_logs=True,
    )

    preparer_controles >> controler_regles


audit_coherence()

