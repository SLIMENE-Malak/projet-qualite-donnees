# Projet qualité des données de consommation énergétique

Projet M2 DataScale : audit puis nettoyage de données de consommation électrique (Paris, Evry), orchestrés avec **Airflow 3.3.2**, stockés dans **PostgreSQL 16**, le tout lancé avec Docker Compose.

Ce guide permet, après avoir cloné le dépôt, de démarrer l'environnement, de charger les données sources et de calculer les tables cibles. Les commandes sont à lancer dans **PowerShell**, depuis la racine du dépôt.

---

## 1. Prérequis

- **Git**
- **Docker Desktop**, démarré, avec au moins 4 Go de mémoire alloués (*Settings > Resources*).
- Ports libres sur la machine : **8080** (interface Airflow), **5433** (base du projet) et **3000** (Grafana).

Vérification :

```powershell
git --version
docker compose version
```

## 2. Cloner le dépôt sur la branche `develop`

```powershell
git clone -b develop https://github.com/SLIMENE-Malak/projet-qualite-donnees.git
cd projet-qualite-donnees
```

Toujours travailler à partir de `develop`, jamais de `main` (voir la section 8).

## 3. Créer le fichier `.env`

Les mots de passe et les clés ne sont **pas** dans le dépôt, qui est public. Chacun crée son propre `.env` à partir du modèle :

```powershell
Copy-Item .env.example .env
```

Ouvrir `.env` et remplacer **toutes** les valeurs `a_generer` et `changer_moi`. Il n'est pas nécessaire de modifier `AIRFLOW_UID` ni `PROJET_DB_USER`.

**Clé Fernet** : copier le résultat dans `AIRFLOW__CORE__FERNET_KEY`.

```powershell
docker run --rm apache/airflow:3.3.2 python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"
```

**Clés API et JWT** : lancer la commande **deux fois** et copier une valeur différente dans `AIRFLOW__API__SECRET_KEY`, puis dans `AIRFLOW__API_AUTH__JWT_SECRET`.

```powershell
docker run --rm apache/airflow:3.3.2 python -c "import secrets; print(secrets.token_hex(32))"
```

**Mots de passe** : choisir `_AIRFLOW_WWW_USER_PASSWORD` (compte de l'interface), `POSTGRES_AIRFLOW_PASSWORD` et `PROJET_DB_PASSWORD`. Utiliser seulement des lettres et des chiffres : les caractères `@ : / ?` cassent l'URI de connexion.

> `.env` est ignoré par Git : il ne doit jamais être commité ni partagé. S'il manque une variable, `docker compose` refuse de démarrer et indique laquelle.

## 4. Démarrer l'environnement

```powershell
docker compose up -d
```

Le premier démarrage télécharge les images et initialise les bases, ce qui prend quelques minutes. Au passage :

- `airflow-init` crée la base interne d'Airflow et le compte administrateur défini dans `.env` ;
- `postgres-projet` crée la base `qualite_donnees` et ses schémas (`s1`, `s2`, `s3`, `s4`, `cible`, `qualite`) avec `init-db/01_schemas.sql`.

Vérifier que tous les services sont `healthy`. `airflow-init` doit afficher `Exited (0)`, c'est normal :

```powershell
docker compose ps -a
```

Vérifier qu'aucun DAG n'est en erreur :

```powershell
docker compose exec airflow-dag-processor airflow dags list-import-errors
```

La réponse attendue est `No data found`.

Interface Airflow : <http://localhost:8080>, avec les identifiants `_AIRFLOW_WWW_USER_USERNAME` / `_AIRFLOW_WWW_USER_PASSWORD` de `.env`.

## 5. Charger les sources et calculer les cibles

Deux DAGs, à lancer dans cet ordre :

| DAG                  | Rôle                                                                                       |
| -------------------- | ------------------------------------------------------------------------------------------ |
| `chargement_sources` | Recrée les tables `s1` à `s4` et y copie les CSV de `data/`                               |
| `calcul_cibles`      | Calcule `cible.consommation_iris_paris`, `cible.consommation_iris_evry`, `cible.consommation_csp` |

En ligne de commande :

```powershell
docker compose exec airflow-scheduler airflow dags test chargement_sources
docker compose exec airflow-scheduler airflow dags test calcul_cibles
```

Chaque commande doit se terminer par `state=success`. On peut aussi passer par l'interface : activer le DAG (il est en pause à sa création), puis cliquer sur *Trigger*.

Les deux DAGs peuvent être relancés autant de fois que nécessaire : ils recréent les tables sans dupliquer les données.

## 6. Vérifier le contenu de la base

**En ligne de commande** (`\q` pour quitter) :

```powershell
docker compose exec postgres-projet psql -U projet -d qualite_donnees
```

**Avec un client graphique** (DBeaver, pgAdmin, extension PostgreSQL de VS Code) :

| Paramètre    | Valeur                                    |
| ------------ | ----------------------------------------- |
| Hôte         | `localhost`                               |
| Port         | `5433`                                    |
| Base         | `qualite_donnees`                         |
| Utilisateur  | `PROJET_DB_USER` de `.env` (`projet`)     |
| Mot de passe | `PROJET_DB_PASSWORD` de `.env`            |

Requête de contrôle :

```sql
SELECT 's1.population' AS table_chargee, count(*) FROM s1.population
UNION ALL SELECT 's1.consommation', count(*) FROM s1.consommation
UNION ALL SELECT 's2.population', count(*) FROM s2.population
UNION ALL SELECT 's2.consommation', count(*) FROM s2.consommation
UNION ALL SELECT 's3.csp', count(*) FROM s3.csp
UNION ALL SELECT 's4.iris', count(*) FROM s4.iris
UNION ALL SELECT 'cible.consommation_iris_paris', count(*) FROM cible.consommation_iris_paris
UNION ALL SELECT 'cible.consommation_iris_evry', count(*) FROM cible.consommation_iris_evry
UNION ALL SELECT 'cible.consommation_csp', count(*) FROM cible.consommation_csp;
```

Résultat attendu :

| Table                          | Lignes |
| ------------------------------ | ------ |
| s1.population, s2.population   | 12 chacune |
| s1.consommation                | 13     |
| s2.consommation                | 12     |
| s3.csp                         | 6      |
| s4.iris                        | 13     |
| cible.consommation_iris_paris  | 6      |
| cible.consommation_iris_evry   | 6      |
| cible.consommation_csp         | 6      |

> Les CSV de `data/` contiennent volontairement des défauts : codes postaux invalides (`750050`, `91000a`), valeurs manquantes, CSP sans catégorie, unités différentes entre Paris et Evry, adresses écrites différemment entre Population et Consommation. C'est ce que la pipeline de détection mesure et ce que la pipeline d'amélioration corrige. **Ne jamais modifier les fichiers de `data/`.**

## 6 bis. Pipeline d'amélioration

La détection (`pipeline_qualite_global`) et l'amélioration (`pipeline_amelioration`) sont deux pipelines séparées.

- Les sources `s1` à `s4` ne sont **jamais modifiées**. `initialisation_nettoyage` les recopie dans le schéma `nettoyage` (`nettoyage.s1_population`, `nettoyage.s2_consommation`, `nettoyage.s3_csp`, ...).
- Chaque DAG `nettoyage_<facteur>` corrige ces copies, dans l'ordre : conformité → complétude → hétérogénéité → cohérence → doublons.
- Toute valeur ajoutée est tracée par deux colonnes : `<colonne>_impute` (valeur estimée ou mesurée) et `<colonne>_methode`.
- Chaque nettoyage historise ses mesures « après » dans `qualite.historique_qualite`. L'objet et la métrique gardent le même nom avant et après ; la colonne `etape` (`brut`, `nettoye`, `final`) les distingue.
- Dernière étape : `calcul_cibles_nettoyees` recalcule les trois cibles à partir de `nettoyage.*` dans le schéma `cible_nettoyee` (valeurs imputées, CSP traduite, poids des doublons), puis les compare à `cible.*` (tâche `comparer_avant_apres`).
- Les cibles sont mesurées de la même façon avant (`audit_cibles`, dans la pipeline de détection) et après (`calcul_cibles_nettoyees`).

```powershell
docker compose exec airflow-scheduler airflow dags test pipeline_amelioration
```

- **Cohérence inter-table** : l'Isolation Forest repère les combinaisons CSP / salaire / consommation atypiques, et quatre règles SQL vérifient les liens entre les tables (`dags/sql/audit/regles_coherence.sql`, résultats dans `qualite.controles_coherence`). Les liens absents sont signalés, jamais inventés : ce taux peut rester le même après nettoyage.
- Les pipelines déclenchent d'autres DAGs : **tous les DAGs du projet doivent être activés** dans l'interface, sinon la pipeline attend sans fin.

Pour lancer un nettoyage seul, exécuter d'abord `initialisation_nettoyage` (qui efface les corrections précédentes), puis le DAG du facteur.

## 6 ter. Métamodèle de qualité

Quatre tables du schéma `qualite`, créées par `creation_historique_qualite` :

| Table | Question |
| --- | --- |
| `execution` | Quand, quelle pipeline, quel statut, sur quelle version des sources (nombre de lignes et empreinte) ? |
| `metrique` | Que mesure-t-on et comment (définition, formule, unité, sens) ? |
| `historique_qualite` | Quel résultat (valeur, numérateur, dénominateur, paramètres), à quelle étape ? |
| `correction` | Qu'a-t-on changé ou signalé, avec quelle méthode ? |

```sql
SELECT * FROM qualite.execution ORDER BY date_debut DESC;                      -- choisir une exécution
SELECT * FROM qualite.v_fiche_execution WHERE id_execution = '...';            -- tout ce qui s'y est passé
SELECT * FROM qualite.v_avant_apres ORDER BY facteur, objet;                   -- bilan de tous les facteurs
SELECT * FROM qualite.v_evolution WHERE metrique = 'taux_completude';          -- évolution dans le temps
```

**Ajouter une métrique** : la déclarer d'abord dans `creation_metamodele.sql`, sinon la base refuse la mesure. Un script d'historisation commence par `{% include 'qualite/_contexte.sql' %}` et finit par `{% include 'qualite/_sans_doublon.sql' %}`. S'il utilise `parameters`, ajouter `split_statements=True`. Les mesures antérieures au métamodèle (`id_execution` NULL) sont conservées et ignorées par les vues.

## 6 quater. Tableau de bord Grafana

<http://localhost:3000/d/qd-1-ensemble?kiosk> (plein écran), consultation sans connexion, quatre pages avec le menu en haut. Ajouter `GRAFANA_ADMIN_PASSWORD` et `GRAFANA_DB_PASSWORD` à son `.env` (modèle dans `.env.example`), puis `docker compose up -d`.

| Page | Contenu |
| --- | --- |
| 1. Vue d'ensemble | Cinq facteurs avant et après, étapes de la dernière pipeline lancée (rafraîchies toutes les 5 secondes), exemples de corrections |
| 2. Facteurs | Un facteur à la fois, choisi avec les boutons : mesures et corrections |
| 3. Données calculées | Les trois tables cibles, avant et après nettoyage |
| 4. Historique | Cliquer sur une exécution : résultats mesurés et corrections effectuées |

- Les pages sont vides ou en erreur tant que les deux pipelines n'ont pas tourné une fois.
- Grafana lit les deux bases avec le compte `grafana_lecture`, en lecture seule, créé par le service `grafana-init`. Dans la base d'Airflow, il ne voit que les colonnes utiles.
- Les pages sont les fichiers `grafana/dashboards/*.json`.
- Si Airflow n'est pas sur le port 8080, ajouter `&var-airflow=http://localhost:<port>` à l'adresse ci-dessus.

## 7. Arrêter, redémarrer, repartir de zéro

```powershell
docker compose down      # arrête les conteneurs, les données sont conservées
docker compose up -d     # redémarre
```

Pour repartir d'une base vide, par exemple après une modification de `init-db/01_schemas.sql` ou des mots de passe de `.env` :

```powershell
docker compose down -v   # ATTENTION : supprime les volumes, donc les bases et l'historique Airflow
docker compose up -d
```

Relancer ensuite les DAGs de la section 5.

## 8. Travailler à plusieurs

- `main` contient les versions stables. `develop` est la branche d'intégration.
- Une branche par facteur de qualité, créée depuis `develop` :

  ```powershell
  git switch develop
  git pull
  git switch -c facteur/completude
  ```

- Les pull requests se font vers `develop`, jamais vers `main`.
- Sur une branche de facteur, ne modifier que les fichiers de ce facteur (`dags/audit_<facteur>.py`, `dags/nettoyage_<facteur>.py`, `dags/sql/audit/<facteur>.sql`, `dags/sql/nettoyage/<facteur>.sql`). **Prévenir le groupe** avant de toucher aux fichiers communs :
  - `docker-compose.yaml`, `config/airflow.cfg`, `.env.example` ;
  - `init-db/01_schemas.sql` ;
  - `dags/chargement_sources.py`, `dags/calcul_cibles.py`, `dags/sql/chargement/`, `dags/sql/cibles/` ;
  - tables du schéma `qualite`.
- Après chaque modification d'un DAG, vérifier les erreurs d'import (section 4).
- Aucun secret dans le code : toute nouvelle variable secrète va dans `.env`, avec une valeur fictive dans `.env.example`.

## 9. Organisation du dépôt

```
docker-compose.yaml        Services : Airflow, Postgres interne d'Airflow, postgres-projet, Redis
.env.example               Modèle de .env (valeurs fictives)
config/airflow.cfg         Configuration Airflow (sans clé)
init-db/01_schemas.sql     Création des schémas, au premier démarrage de postgres-projet
data/                      CSV sources, à ne pas modifier
dags/
  chargement_sources.py    CSV -> s1..s4
  calcul_cibles.py         s1..s4 -> cible.*
  audit_<facteur>.py       Mesure d'un facteur, historisée dans qualite.historique_qualite
  pipeline_qualite_global.py  Pipeline de détection (tous les audits)
  initialisation_nettoyage.py s1..s4 -> nettoyage.*
  nettoyage_<facteur>.py   Correction d'un facteur dans nettoyage.*
  calcul_cibles_nettoyees.py nettoyage.* -> cible_nettoyee.*, comparaison avec cible.*
  pipeline_amelioration.py Pipeline d'amélioration (tous les nettoyages, dans l'ordre)
  commun/                  Code partagé entre DAGs (règle de détection des doublons)
  sql/
    chargement/            Création des tables sources et COPY des CSV
    cibles/                Requêtes des trois tables cibles
    cibles_nettoyees/      Les mêmes cibles, calculées sur les tables nettoyées
    audit/                 Requêtes d'audit, une par facteur
    nettoyage/             Requêtes de nettoyage, une par facteur
    qualite/               Métamodèle : historique des mesures de qualité
```

## 10. Problèmes fréquents

| Symptôme | Cause et solution |
| --- | --- |
| `required variable ... is missing a value` au `docker compose up` | Variable absente ou vide dans `.env`. La compléter (section 3). |
| `port is already allocated` (8080 ou 5433) | Un autre programme utilise le port, par exemple un Postgres local. L'arrêter ou changer le port dans `docker-compose.yaml`, sans commiter ce changement. |
| `password authentication failed` | Le mot de passe de `.env` a changé après la création du volume. Remettre l'ancien, ou repartir de zéro avec `docker compose down -v` (section 7). |
| Un DAG n'apparaît pas dans l'interface | Attendre environ 30 secondes, puis vérifier les erreurs d'import (section 4). |
| Les services restent en `starting` ou redémarrent en boucle | Mémoire insuffisante : augmenter la mémoire de Docker Desktop (4 Go minimum). Consulter les journaux avec `docker compose logs airflow-scheduler`. |
| Une commande `docker compose exec` échoue avec `service is not running` | Lancer `docker compose up -d` d'abord. |
