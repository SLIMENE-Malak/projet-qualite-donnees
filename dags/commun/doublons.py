"""
Détection des doublons de personnes (Population Paris et Evry).

Module partagé par audit_doublons (mesure sur les sources) et
nettoyage_doublons (correction sur les tables nettoyées) : les deux
appliquent exactement la même règle, donc annoncent les mêmes doublons.

Règle de décision, pour chaque paire de personnes :
  * Identité = moyenne des similarités de Levenshtein du nom et du prénom
    (après normalisation : minuscules, sans accents ni ponctuation).
    En dessous de SEUIL_IDENTITE, les deux personnes sont distinctes.
  * Entre Paris et Evry, les adresses sont forcément différentes (deux
    villes) : l'adresse ne permet ni de confirmer ni d'infirmer un doublon.
    La confirmation vient de la CSP, traduite en id_csp.
  * Dans une même ville, l'adresse redevient un critère : deux homonymes à
    deux adresses différentes ne sont pas des doublons. La similarité des
    adresses combine Levenshtein et une représentation vectorielle (cosinus).
  * Décision :
      doublon_certain  : identité exacte et CSP concordante
      doublon_probable : identité proche, ou CSP inconnue / contradictoire
      distinct         : sinon
  * Une personne n'a qu'un seul double : seules les correspondances
    mutuelles (chacune est le meilleur candidat de l'autre) sont retenues.
"""

import logging
import re
import unicodedata

import pandas as pd


SEUIL_IDENTITE = 0.85
SEUIL_ADRESSE = 0.75

MODELE_ADRESSE = "sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2"

# id_csp : Paris écrit la CSP en libellé (traduit par s3.correspondance_csp),
# Evry en code. Un libellé sans catégorie (Etudiant, Retraitée) donne NULL.
REQUETE_PERSONNES = """
SELECT 's1' AS source, p.id_personne, p.nom, p.prenom, p.adresse, s.id_csp
FROM {table_paris} p
    LEFT JOIN s3.correspondance_csp m ON m.libelle_source = TRIM(p.csp)
    LEFT JOIN s3.csp s ON s.id_csp = m.id_csp
UNION ALL
SELECT 's2', p.id_personne, p.nom, p.prenom, p.adresse, s.id_csp
FROM {table_evry} p
    LEFT JOIN s3.csp s ON s.id_csp = TRIM(p.csp)
ORDER BY 1, 2
"""

COLONNES_PAIRES = [
    "source_a", "id_a", "nom_a", "prenom_a", "adresse_a", "id_csp_a",
    "source_b", "id_b", "nom_b", "prenom_b", "adresse_b", "id_csp_b",
    "sim_nom", "sim_prenom", "score_identite", "score_adresse",
    "csp", "score_global", "decision", "regle",
]


# ============================================================
# 1. NORMALISATION ET SIMILARITE
# ============================================================

def normaliser_texte(valeur):
    """Minuscules, sans accents, sans ponctuation, espaces réduits."""
    if valeur is None or pd.isna(valeur):
        return ""
    texte = unicodedata.normalize("NFKD", str(valeur).lower())
    texte = "".join(c for c in texte if not unicodedata.combining(c))
    texte = re.sub(r"[^a-z0-9\s]", " ", texte)
    return re.sub(r"\s+", " ", texte).strip()


def distance_levenshtein(texte1, texte2):
    """Nombre minimal d'insertions, suppressions et substitutions."""
    if texte1 == texte2:
        return 0
    if not texte1:
        return len(texte2)
    if not texte2:
        return len(texte1)
    precedente = list(range(len(texte2) + 1))
    for i, c1 in enumerate(texte1, start=1):
        courante = [i]
        for j, c2 in enumerate(texte2, start=1):
            courante.append(min(
                courante[j - 1] + 1,
                precedente[j] + 1,
                precedente[j - 1] + (c1 != c2),
            ))
        precedente = courante
    return precedente[-1]


def similarite_levenshtein(texte1, texte2):
    """Similarité entre 0 et 1 (1 = chaînes identiques)."""
    if not texte1 or not texte2:
        return 0.0
    return 1 - distance_levenshtein(texte1, texte2) / max(len(texte1), len(texte2))


# ============================================================
# 2. CHARGEMENT
# ============================================================

def charger_personnes(hook, table_paris, table_evry):
    """Personnes des deux villes, avec leur CSP traduite en id_csp."""
    personnes = hook.get_df(
        REQUETE_PERSONNES.format(table_paris=table_paris, table_evry=table_evry)
    ).reset_index(drop=True)
    for colonne in ["nom", "prenom", "adresse"]:
        personnes[colonne + "_norm"] = personnes[colonne].apply(normaliser_texte)
    return personnes


def similarites_adresses(personnes):
    """Matrice des similarités cosinus des adresses (représentation vectorielle)."""
    # Import ici : le modèle est lourd, inutile lors de l'analyse des DAGs.
    from sentence_transformers import SentenceTransformer

    modele = SentenceTransformer(MODELE_ADRESSE, local_files_only=True)
    vecteurs = modele.encode(
        personnes["adresse_norm"].tolist(),
        normalize_embeddings=True,
        show_progress_bar=False,
    )
    return vecteurs @ vecteurs.T


# ============================================================
# 3. COMPARAISON ET DECISION
# ============================================================

def concordance_csp(csp_a, csp_b):
    if pd.isna(csp_a) or pd.isna(csp_b):
        return "inconnue"
    return "concordante" if csp_a == csp_b else "contradictoire"


def decider(meme_source, score_identite, score_adresse, csp):
    """Renvoie (decision, regle) pour une paire."""
    if score_identite < SEUIL_IDENTITE:
        return "distinct", "identite_differente"
    if meme_source and score_adresse is not None and score_adresse < SEUIL_ADRESSE:
        return "distinct", "homonymes_meme_ville_adresses_differentes"
    if csp == "contradictoire":
        return "doublon_probable", "csp_contradictoire"
    if meme_source and score_adresse is None:
        return "doublon_probable", "meme_ville_adresse_manquante"
    if score_identite == 1 and csp == "concordante":
        return "doublon_certain", "identite_exacte_csp_concordante"
    if csp == "inconnue":
        return "doublon_probable", "csp_inconnue"
    return "doublon_probable", "identite_proche"


def comparer_personnes(personnes):
    """Compare toutes les paires de personnes (Paris-Evry et intra-ville)."""
    cosinus = similarites_adresses(personnes)
    lignes = personnes.to_dict("records")
    paires = []

    for i in range(len(lignes)):
        for j in range(i + 1, len(lignes)):
            a, b = lignes[i], lignes[j]
            meme_source = a["source"] == b["source"]

            sim_nom = similarite_levenshtein(a["nom_norm"], b["nom_norm"])
            sim_prenom = similarite_levenshtein(a["prenom_norm"], b["prenom_norm"])
            score_identite = (sim_nom + sim_prenom) / 2

            # L'adresse n'est comparée que dans une même ville
            score_adresse = None
            if meme_source and a["adresse_norm"] and b["adresse_norm"]:
                sim_lev = similarite_levenshtein(a["adresse_norm"], b["adresse_norm"])
                sim_sem = max(0.0, min(1.0, float(cosinus[i, j])))
                score_adresse = (sim_lev + sim_sem) / 2

            csp = concordance_csp(a["id_csp"], b["id_csp"])
            decision, regle = decider(meme_source, score_identite, score_adresse, csp)

            if meme_source:
                score_global = (sim_nom + sim_prenom + (score_adresse or 0)) / 3
            else:
                score_global = score_identite

            paires.append({
                "source_a": a["source"], "id_a": a["id_personne"],
                "nom_a": a["nom"], "prenom_a": a["prenom"],
                "adresse_a": a["adresse"], "id_csp_a": a["id_csp"],
                "source_b": b["source"], "id_b": b["id_personne"],
                "nom_b": b["nom"], "prenom_b": b["prenom"],
                "adresse_b": b["adresse"], "id_csp_b": b["id_csp"],
                "sim_nom": sim_nom, "sim_prenom": sim_prenom,
                "score_identite": score_identite, "score_adresse": score_adresse,
                "csp": csp, "score_global": score_global,
                "decision": decision, "regle": regle,
            })

    return pd.DataFrame(paires, columns=COLONNES_PAIRES)


def retenir_correspondances_mutuelles(paires):
    """Garde les paires candidates où chacun est le meilleur candidat de l'autre."""
    candidates = paires[paires["decision"] != "distinct"].copy()
    if candidates.empty:
        return candidates

    candidates["cle_a"] = candidates["source_a"] + ":" + candidates["id_a"].astype(str)
    candidates["cle_b"] = candidates["source_b"] + ":" + candidates["id_b"].astype(str)

    # Meilleur score de chaque enregistrement, qu'il soit côté a ou côté b
    scores = pd.concat([
        candidates[["cle_a", "score_global"]].rename(columns={"cle_a": "cle"}),
        candidates[["cle_b", "score_global"]].rename(columns={"cle_b": "cle"}),
    ])
    meilleur = scores.groupby("cle")["score_global"].max()

    mutuelles = candidates[
        (candidates["score_global"] == candidates["cle_a"].map(meilleur))
        & (candidates["score_global"] == candidates["cle_b"].map(meilleur))
    ]
    # En cas d'égalité, un enregistrement ne garde qu'une seule paire
    mutuelles = mutuelles.sort_values(["score_global", "cle_a", "cle_b"], ascending=[False, True, True])
    mutuelles = mutuelles.drop_duplicates("cle_a").drop_duplicates("cle_b")

    return mutuelles.drop(columns=["cle_a", "cle_b"]).reset_index(drop=True)


def detecter_doublons(hook, table_paris, table_evry):
    """Charge les personnes et renvoie (personnes, doublons retenus)."""
    personnes = charger_personnes(hook, table_paris, table_evry)
    paires = comparer_personnes(personnes)
    doublons = retenir_correspondances_mutuelles(paires)
    logging.info(
        "%s personnes, %s paires comparées, %s doublons retenus",
        len(personnes), len(paires), len(doublons),
    )
    return personnes, doublons


# ============================================================
# 4. METRIQUES, ENREGISTREMENT, AFFICHAGE
# ============================================================

def calculer_metriques(personnes, doublons):
    total = len(personnes)
    nb_paris = int((personnes["source"] == "s1").sum())
    nb_evry = int((personnes["source"] == "s2").sum())
    nb_paires = len(doublons)
    inter_sources = int((doublons["source_a"] != doublons["source_b"]).sum()) if nb_paires else 0
    return {
        "nb_enregistrements": total,
        "nb_doublons_certains": int((doublons["decision"] == "doublon_certain").sum()) if nb_paires else 0,
        "nb_doublons_probables": int((doublons["decision"] == "doublon_probable").sum()) if nb_paires else 0,
        # Une paire = un enregistrement redondant
        "taux_redondance": 100.0 * nb_paires / total if total else 0.0,
        "taux_unicite": 100.0 * (total - nb_paires) / total if total else 0.0,
        "taux_correspondance_inter_sources": (
            100.0 * inter_sources / min(nb_paris, nb_evry) if min(nb_paris, nb_evry) else 0.0
        ),
    }


def _valeur_sql(valeur):
    """Convertit les types pandas / numpy en types Python acceptés par psycopg2."""
    if valeur is None or (not isinstance(valeur, str) and pd.isna(valeur)):
        return None
    if hasattr(valeur, "item"):
        return valeur.item()
    return valeur


def enregistrer_paires(hook, table, doublons):
    """(Re)crée la table des doublons retenus et y écrit les paires."""
    hook.run(f"""
        DROP TABLE IF EXISTS {table};
        CREATE TABLE {table} (
            source_a TEXT, id_a TEXT, nom_a TEXT, prenom_a TEXT, adresse_a TEXT, id_csp_a TEXT,
            source_b TEXT, id_b TEXT, nom_b TEXT, prenom_b TEXT, adresse_b TEXT, id_csp_b TEXT,
            sim_nom NUMERIC, sim_prenom NUMERIC, score_identite NUMERIC, score_adresse NUMERIC,
            csp TEXT, score_global NUMERIC, decision TEXT, regle TEXT,
            PRIMARY KEY (source_a, id_a, source_b, id_b)
        );
    """)
    if doublons.empty:
        return
    lignes = [
        tuple(_valeur_sql(v) for v in ligne)
        for ligne in doublons[COLONNES_PAIRES].itertuples(index=False)
    ]
    hook.insert_rows(table, lignes, target_fields=COLONNES_PAIRES)


def journaliser(doublons, metriques):
    if doublons.empty:
        logging.info("Aucun doublon détecté.")
    else:
        affichage = doublons[[
            "source_a", "id_a", "nom_a", "prenom_a", "source_b", "id_b",
            "nom_b", "prenom_b", "score_identite", "score_adresse", "csp",
            "decision", "regle",
        ]].round(4)
        logging.info("Doublons retenus :\n%s", affichage.to_string(index=False))
    for nom, valeur in metriques.items():
        logging.info("%s : %s", nom, round(valeur, 2) if isinstance(valeur, float) else valeur)
