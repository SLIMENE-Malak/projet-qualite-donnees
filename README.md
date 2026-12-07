# Energy Consumption Data Quality

![Python](https://img.shields.io/badge/Python-3776AB?style=for-the-badge&logo=python&logoColor=white)
![SQL](https://img.shields.io/badge/SQL-336791?style=for-the-badge&logo=postgresql&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL_16-4169E1?style=for-the-badge&logo=postgresql&logoColor=white)
![Apache Airflow](https://img.shields.io/badge/Airflow_3-017CEE?style=for-the-badge&logo=apacheairflow&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-F46800?style=for-the-badge&logo=grafana&logoColor=white)
![scikit-learn](https://img.shields.io/badge/scikit--learn-F7931E?style=for-the-badge&logo=scikitlearn&logoColor=white)
![PyTorch](https://img.shields.io/badge/PyTorch-EE4C2C?style=for-the-badge&logo=pytorch&logoColor=white)
![Hugging Face](https://img.shields.io/badge/Sentence_Transformers-FFD21E?style=for-the-badge&logo=huggingface&logoColor=black)

M2 DataScale project: **auditing**, then **improving** the quality of electricity consumption data from four sources (Paris, Evry, socio-professional categories, IRIS statistical areas), in order to compute three reliable indicators:

- average annual consumption per IRIS area in Paris;
- average annual consumption per IRIS area in Evry-Courcouronnes;
- average annual consumption and average salary per socio-professional category (CSP).

The source files (`data/`) are **deliberately flawed** and are never modified: their defects are what the audit measures and what the cleaning corrects.

---

## What has been done

### Architecture

| Component | Role |
| --- | --- |
| **Audit** | Measures the quality of the sources and of the target tables, read-only |
| **Cleaning** | Corrects copies of the sources (`nettoyage` schema), never the sources themselves |
| **Metadata** | Records every run, every measurement and every correction (`qualite` schema) |
| **Dashboard** | Displays the results in Grafana: before / after, live pipeline monitoring, history |

Each quality factor is an independent Airflow DAG, for both audit and cleaning. Two pipelines chain them together:

- `pipeline_qualite_global`: loading → audit of the 5 factors in parallel, and audit of the target tables;
- `pipeline_amelioration`: loading → cleaning of the 5 factors (conformity → completeness → heterogeneity → consistency → duplicates) → target tables recomputed on the cleaned data.

### The five quality factors

| Factor | Audit | Cleaning | Before → after |
| --- | --- | --- | --- |
| **Conformity** | Format of postal codes and addresses (regular expressions) | Postal codes fixed, addresses rewritten as `N street, ZIP City` | Postal codes 92 % / 75 % → 100 % |
| **Completeness** | Share of non-null values per column | Imputation by median (street, then city), estimated salary; nothing is invented without a source | Evry consumption 58 % → 92 % |
| **Duplicates** | Levenshtein on last and first name, embeddings + cosine similarity on the address | Unified identifier and weighting: each person counts only once | Redundancy 25 % → 0 % |
| **Heterogeneity** | Scale ratio of Evry / Paris consumption | Paris converted from W/day to kW/day, blocking check | Ratio 0.006 → 0.58 |
| **Consistency** | Cross-table SQL rules + Isolation Forest | Outliers quarantined, human review, missing links flagged | Atypical cases 2 → 1 |

---

## Installation

### 1. Prerequisites

- **Git**
- **Docker Desktop**, running, with at least 4 GB of memory (*Settings > Resources*)
- Free ports: **8080** (Airflow), **5433** (project database), **3000** (Grafana)

The commands below are for **PowerShell**, run from the repository root.

### 2. Clone the repository

```powershell
git clone -b develop https://github.com/SLIMENE-Malak/projet-qualite-donnees.git
cd projet-qualite-donnees
```

### 3. Create the `.env` file

Secrets are not stored in the repository. Create your own `.env` from the template:

```powershell
Copy-Item .env.example .env
```

Then replace **every** `a_generer` and `changer_moi` value in `.env`:

- `AIRFLOW__CORE__FERNET_KEY`:

  ```powershell
  docker run --rm apache/airflow:3.3.2 python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"
  ```

- `AIRFLOW__API__SECRET_KEY` and `AIRFLOW__API_AUTH__JWT_SECRET` (a different value for each):

  ```powershell
  docker run --rm apache/airflow:3.3.2 python -c "import secrets; print(secrets.token_hex(32))"
  ```

- the passwords (`_AIRFLOW_WWW_USER_PASSWORD`, `POSTGRES_AIRFLOW_PASSWORD`, `PROJET_DB_PASSWORD`, `GRAFANA_ADMIN_PASSWORD`, `GRAFANA_DB_PASSWORD`): **letters and digits only**.

> Never commit `.env`. If a variable is missing, `docker compose` refuses to start and tells you which one.

### 4. Start

```powershell
docker compose up -d --build
```

The first start builds the Airflow image (including the embedding model) and initialises the databases: allow several minutes. Then check that the services are `healthy` and that no DAG has an import error:

```powershell
docker compose ps -a
docker compose exec airflow-dag-processor airflow dags list-import-errors
```

### 5. Enable the DAGs and run the pipelines

Airflow pauses every new DAG, and the pipelines can only trigger active DAGs:

```powershell
docker compose exec airflow-scheduler airflow dags unpause --treat-dag-id-as-regex -y ".*"
```

Run the audit pipeline, then the improvement pipeline:

```powershell
docker compose exec airflow-scheduler airflow dags trigger pipeline_qualite_global
docker compose exec airflow-scheduler airflow dags trigger pipeline_amelioration
```

Each factor can also be run on its own, for example:

```powershell
docker compose exec airflow-scheduler airflow dags test audit_conformite
```

### 6. View the results

| Tool | Address | Credentials |
| --- | --- | --- |
| Airflow UI | <http://localhost:8080> | `_AIRFLOW_WWW_USER_USERNAME` / `_AIRFLOW_WWW_USER_PASSWORD` from `.env` |
| Grafana dashboard | <http://localhost:3000/d/qd-1-ensemble?kiosk> | none (read-only) |
| Project database (DBeaver, pgAdmin…) | `localhost:5433`, database `qualite_donnees` | `PROJET_DB_USER` / `PROJET_DB_PASSWORD` from `.env` |

The Grafana pages stay empty until both pipelines have run once.

Before / after summary in SQL:

```powershell
docker compose exec postgres-projet psql -U projet -d qualite_donnees -c "SELECT facteur, objet, metrique, avant, apres, evolution FROM qualite.v_avant_apres ORDER BY facteur, objet"
```

### 7. Stop

```powershell
docker compose down       # stops the containers, data is kept
docker compose down -v    # WARNING: also deletes the databases (start from scratch)
```

---

## Repository layout

```
docker-compose.yaml, Dockerfile   Services: Airflow, PostgreSQL, Grafana
data/                             Source CSV files (never modify)
init-db/                          Database schema creation
dags/
  chargement_sources.py           CSV -> s1..s4
  calcul_cibles.py                s1..s4 -> cible.*
  audit_<factor>.py               Audit of one factor
  nettoyage_<factor>.py           Cleaning of one factor
  calcul_cibles_nettoyees.py      nettoyage.* -> cible_nettoyee.*
  pipeline_qualite_global.py      Audit pipeline
  pipeline_amelioration.py        Improvement pipeline
  commun/                         Shared code (duplicates, metadata model)
  sql/                            All SQL queries, by component
grafana/                          Dashboard pages and configuration
```

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `required variable ... is missing a value` | Fill in the variable in `.env` |
| `port is already allocated` | Free the port (8080, 5433 or 3000) |
| `password authentication failed` | The password changed after the database was created: restore the old one, or run `docker compose down -v` |
| A pipeline waits forever | A child DAG is paused: run the `unpause` command from step 5 again |
| Services keep restarting | Give Docker Desktop more memory (4 GB minimum) |
