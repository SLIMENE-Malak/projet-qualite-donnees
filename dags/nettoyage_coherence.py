from datetime import datetime
import json
import logging

import pandas as pd

from airflow.sdk import dag, task
from airflow.providers.postgres.hooks.postgres import PostgresHook
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator


# ============================================================
# PARAMETRES DU PROCESSUS DE REMEDIATION
# ============================================================

CONTAMINATION = 0.15
RANDOM_STATE = 42
VARIABLES = ["id_csp", "salaire_moyen", "nb_kw_jour"]

FICHIER_SQL_EXTRACTION = (
    "/opt/airflow/dags/sql/nettoyage/coherence_inter_table_nettoyee.sql"
)
FICHIER_SQL_INIT_TABLES = "qualite/creation_tables_remediation_coherence.sql"
FICHIER_SQL_QUARANTAINE = "nettoyage/preparer_quarantaine_coherence.sql"
FICHIER_SQL_HISTORISATION = "nettoyage/historiser_amelioration_coherence.sql"

# Protection des cibles : au-dela, une consommation est ecartee du calcul des moyennes.
# Ce seuil est un choix du projet, pas une mesure de coherence inter-table.
SEUIL_CONSO_ABERRANTE_KWH = 100.0


# ============================================================
# DAG : AMELIORATION & REMEDIATION DE LA COHERENCE INTER-TABLE
# ============================================================
# S'exécute après la complétude et l'hétérogénéité, sur les tables nettoyage.* :
# CSP traduite, salaire de la CSP 6 estimé (nettoyage.s3_csp) et Paris en kW/j.
#
# Taux de cohérence avant / après : un seul Isolation Forest est entraîné, sur les
# données avant quarantaine. Le même modèle et le même seuil jugent les deux états.
# Une combinaison encore atypique après remédiation est comptée comme telle.

@dag(
    dag_id="nettoyage_coherence",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    template_searchpath="/opt/airflow/dags/sql",
    tags=["nettoyage", "remediation", "coherence"],
)
def nettoyage_coherence():

    # --------------------------------------------------------
    # 1. TABLES DE SUIVI, ET ANNULATION DE LA QUARANTAINE PRECEDENTE
    # --------------------------------------------------------
    initialiser_tables = SQLExecuteQueryOperator(
        task_id="initialiser_tables_suivi",
        conn_id="postgres_projet",
        sql=FICHIER_SQL_INIT_TABLES,
    )

    preparer_quarantaine = SQLExecuteQueryOperator(
        task_id="preparer_quarantaine",
        conn_id="postgres_projet",
        sql=FICHIER_SQL_QUARANTAINE,
    )

    # --------------------------------------------------------
    # 2. DETECTION, QUALIFICATION ET REMEDIATION
    # --------------------------------------------------------
    @task(task_id="executer_remediation_coherence", multiple_outputs=True)
    def executer_remediation():
        from sklearn.ensemble import IsolationForest
        from sklearn.preprocessing import StandardScaler

        hook = PostgresHook(postgres_conn_id="postgres_projet")

        # ----------------------------------------------------
        # A. Extraction des données nettoyées
        # ----------------------------------------------------
        with open(FICHIER_SQL_EXTRACTION, "r", encoding="utf-8") as f:
            df = hook.get_df(f.read())

        if not df["unite_ok"].all():
            raise ValueError(
                "Consommations de Paris non converties en kW/j : "
                "lancer nettoyage_heterogeneite avant nettoyage_coherence."
            )

        # ----------------------------------------------------
        # B. Isolation Forest : un modèle, appliqué avant et après
        # ----------------------------------------------------
        mesures = df[VARIABLES].apply(pd.to_numeric, errors="coerce")
        evaluable = mesures.notna().all(axis=1)

        X = StandardScaler().fit_transform(mesures[evaluable].values)
        modele = IsolationForest(contamination=CONTAMINATION, random_state=RANDOM_STATE)
        modele.fit(X)

        df["score_anomalie"] = None
        df["is_coherent"] = None
        df.loc[evaluable, "score_anomalie"] = (-modele.score_samples(X)).round(4)
        df.loc[evaluable, "is_coherent"] = modele.predict(X) == 1

        # ----------------------------------------------------
        # C. Qualification : une règle par situation
        # ----------------------------------------------------
        suivi = []
        statuts = []

        def signaler(ligne, colonnes, nature, gravite, cause, regle, valeur, methode, statut):
            population = "s1" if ligne["ville"] == "Paris" else "s2"
            suivi.append((
                ligne["id_personne"], ligne["ville"],
                f"{population}.population x {population}.consommation x s3.csp",
                colonnes, nature, gravite, cause, regle, valeur, None, methode, statut,
            ))

        for _, ligne in df.iterrows():
            conso = ligne["nb_kw_jour"]
            statut = "VALIDE_CONFORME"

            if pd.notna(conso) and float(conso) > SEUIL_CONSO_ABERRANTE_KWH:
                statut = "EN_QUARANTAINE"
                signaler(
                    ligne, "consommation.nb_kw_jour",
                    "INCOHERENCE_STATISTIQUE_CRITIQUE", "CRITIQUE",
                    f"Consommation quotidienne aberrante ({conso} kWh/j) : probable erreur "
                    "de saisie ou compteur collectif rattaché à un particulier.",
                    f"Règle R2 — Quarantaine des consommations > {SEUIL_CONSO_ABERRANTE_KWH:.0f} kWh/j",
                    str(conso), "QUARANTAINE_ISOLATION", statut,
                )
            elif pd.isna(ligne["id_csp"]):
                statut = "HORS_CHAMP_ACTIF"
                signaler(
                    ligne, "population.csp",
                    "INCOHERENCE_REFERENTIEL_NON_ACTIF", "FAIBLE",
                    "Statut sans correspondance dans le référentiel s3.csp (CSP 1 à 6).",
                    "Règle R6 — Hors champ des actifs, conservation pour information.",
                    str(ligne["csp_libelle"]), "AUCUNE", "NON_APPLICABLE_ACTIF",
                )
            elif pd.isna(conso):
                statut = "INCOMPLET_CONSO_ABSENTE"
                signaler(
                    ligne, "consommation.nb_kw_jour",
                    "VALEUR_MANQUANTE_COMPTAGE", "HAUTE",
                    "Consommation absente, non estimée par la complétude.",
                    "Règle R5 — Signalement pour relevé de compteur.",
                    "NULL", "SIGNALEMENT_METIER", "NON_CORRIGIBLE_COMPTAGE_ABSENT",
                )
            elif str(ligne["id_csp"]) == "1" and ligne["ville"] == "Paris":
                statut = "ATYPIQUE_EN_ATTENTE_REVUE"
                signaler(
                    ligne, "population.csp, population.adresse",
                    "INCOHERENCE_STATISTIQUE_MODEREE", "MOYENNE",
                    "Activité agricole déclarée avec résidence dans Paris : rare mais possible.",
                    "Règle R3 — Conservation sans modification, revue humaine.",
                    "CSP=1 (Agriculteur), Paris", "REVUE_MANUELLE", "EN_ATTENTE_VALIDATION",
                )
            elif pd.notna(ligne["is_coherent"]) and not ligne["is_coherent"]:
                statut = "ATYPIQUE_EN_ATTENTE_REVUE"
                signaler(
                    ligne, "population.csp, csp.salaire_moyen, consommation.nb_kw_jour",
                    "INCOHERENCE_STATISTIQUE_MODEREE", "MOYENNE",
                    "Combinaison CSP / salaire / consommation atypique selon l'Isolation "
                    f"Forest (score {ligne['score_anomalie']}), sans cause certaine.",
                    "Règle R4 — Conservation sans modification, revue humaine.",
                    str(conso), "REVUE_MANUELLE", "EN_ATTENTE_VALIDATION",
                )

            statuts.append(statut)

        df["statut_remediation"] = statuts

        # ----------------------------------------------------
        # D. Taux de cohérence, avant et après quarantaine
        # ----------------------------------------------------
        quarantaine = df["statut_remediation"] == "EN_QUARANTAINE"

        def taux_coherence(lignes):
            juges = lignes["is_coherent"].dropna().astype(bool)
            logging.info("%s combinaisons cohérentes sur %s évaluées", juges.sum(), len(juges))
            return round(100.0 * float(juges.mean()), 2)

        taux_avant = taux_coherence(df)
        df_propre = df[~quarantaine]
        taux_apres = taux_coherence(df_propre)
        juges_apres = df_propre["is_coherent"].dropna().astype(bool)

        # ----------------------------------------------------
        # E. Ecriture du suivi, de la quarantaine et des données validées
        # ----------------------------------------------------
        def sql(valeur):
            if valeur is None or pd.isna(valeur):
                return None
            return valeur.item() if hasattr(valeur, "item") else valeur

        def lignes_sql(lignes, colonnes):
            return [tuple(sql(v) for v in l) for l in lignes[colonnes].itertuples(index=False)]

        with hook.get_conn() as conn:
            with conn.cursor() as cur:
                cur.execute("""
                    TRUNCATE qualite.anomalies_coherence_suivi,
                        qualite.quarantaine_coherence,
                        qualite.donnees_coherentes_nettoyees;
                """)
                cur.executemany("""
                    INSERT INTO qualite.anomalies_coherence_suivi (
                        id_enregistrement, ville, tables_impliquees, colonnes_impliquees,
                        nature_anomalie, gravite, cause_identifiee, regle_appliquee,
                        valeur_initiale, valeur_corrigee, methode_correction, statut
                    ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s);
                """, suivi)
                cur.executemany("""
                    INSERT INTO qualite.quarantaine_coherence (
                        id_personne, ville, nom, prenom, id_csp, salaire_moyen,
                        nb_kw_jour_mesure, score_anomalie, motif_quarantaine
                    ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s,
                        'Consommation incompatible avec un logement individuel.');
                """, lignes_sql(df[quarantaine], [
                    "id_personne", "ville", "nom", "prenom", "id_csp",
                    "salaire_moyen", "nb_kw_jour", "score_anomalie",
                ]))
                cur.executemany("""
                    INSERT INTO qualite.donnees_coherentes_nettoyees (
                        id_personne, ville, nom, prenom, id_csp, csp_libelle,
                        salaire_moyen, nb_kw_jour, score_anomalie, is_coherent,
                        statut_remediation
                    ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s);
                """, lignes_sql(df_propre, [
                    "id_personne", "ville", "nom", "prenom", "id_csp", "csp_libelle",
                    "salaire_moyen", "nb_kw_jour", "score_anomalie", "is_coherent",
                    "statut_remediation",
                ]))

                # Les valeurs aberrantes sortent des cibles nettoyées, mais restent
                # conservées dans nb_kw_jour_quarantaine.
                for table in ("nettoyage.s1_consommation", "nettoyage.s2_consommation"):
                    cur.execute(f"""
                        UPDATE {table}
                        SET nb_kw_jour_quarantaine = nb_kw_jour,
                            nb_kw_jour = NULL,
                            coherence_quarantaine = TRUE
                        WHERE nb_kw_jour > %s;
                    """, (SEUIL_CONSO_ABERRANTE_KWH,))
            conn.commit()

        # ----------------------------------------------------
        # F. Bilan
        # ----------------------------------------------------
        bilan = {
            "taux_coherence_avant": taux_avant,
            "taux_coherence_apres": taux_apres,
            "nb_anomalies_detectees": len(suivi),
            "nb_mises_en_quarantaine": int(quarantaine.sum()),
            "nb_en_attente_revue": statuts.count("ATYPIQUE_EN_ATTENTE_REVUE"),
            "nb_hors_champ": statuts.count("HORS_CHAMP_ACTIF"),
            "nb_atypiques": int((~juges_apres).sum()),
            "nb_evaluables": int(len(juges_apres)),
        }
        for nom, valeur in bilan.items():
            logging.info("%s : %s", nom, valeur)
        return bilan

    bilan = executer_remediation()

    # --------------------------------------------------------
    # 3. HISTORISATION DANS LE METAMODELE QUALITE
    # --------------------------------------------------------
    enregistrer_amelioration = SQLExecuteQueryOperator(
        task_id="enregistrer_historique_amelioration",
        conn_id="postgres_projet",
        sql=FICHIER_SQL_HISTORISATION,
        # requête paramétrée : une commande à la fois (contexte, puis mesures)
        split_statements=True,
        parameters={
            **{
                cle: bilan[cle]
                for cle in (
                    "nb_anomalies_detectees",
                    "nb_mises_en_quarantaine",
                    "nb_en_attente_revue",
                    "nb_hors_champ",
                    "nb_atypiques",
                    "nb_evaluables",
                )
            },
            "parametres": json.dumps({
                "contamination": CONTAMINATION,
                "random_state": RANDOM_STATE,
                "seuil_quarantaine_kwh_jour": SEUIL_CONSO_ABERRANTE_KWH,
            }),
        },
    )

    # --------------------------------------------------------
    # 4. REGLES DE COHERENCE APRES NETTOYAGE (meme script que l'audit)
    # --------------------------------------------------------
    preparer_controles = SQLExecuteQueryOperator(
        task_id="preparer_controles",
        conn_id="postgres_projet",
        sql="qualite/creation_controles_coherence.sql",
    )

    controler_regles = SQLExecuteQueryOperator(
        task_id="controler_regles_coherence",
        conn_id="postgres_projet",
        sql="audit/regles_coherence.sql",
        params={"phase": "nettoyage"},
        show_return_value_in_logs=True,
    )

    initialiser_tables >> preparer_quarantaine >> bilan >> enregistrer_amelioration
    [preparer_controles, bilan] >> controler_regles


nettoyage_coherence()
