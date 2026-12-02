"""
Métamodèle de qualité : lien entre une pipeline et les DAGs qu'elle déclenche.

Chaque pipeline correspond à une ligne de qualite.execution. Son identifiant
(<dag_id>__<run_id>) est transmis à tous les DAGs déclenchés par le paramètre
"id_execution". Les scripts d'historisation le lisent dans qualite/_contexte.sql.
"""

from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator
from airflow.providers.standard.operators.trigger_dagrun import TriggerDagRunOperator

CONN_ID = "postgres_projet"


def declencher(task_id, dag_id):
    """Déclenche un DAG, attend sa fin et le rattache à l'exécution de la pipeline."""
    return TriggerDagRunOperator(
        task_id=task_id,
        trigger_dag_id=dag_id,
        conf={"id_execution": "{{ dag.dag_id }}__{{ run_id }}"},
        wait_for_completion=True,
        poke_interval=5,
        deferrable=True,
    )


def requete(task_id, fichier, **options):
    return SQLExecuteQueryOperator(
        task_id=task_id, conn_id=CONN_ID, sql=fichier, **options
    )


def marquer_echec(context):
    """Callback d'échec d'une pipeline : l'exécution est marquée 'echec'."""
    from airflow.providers.postgres.hooks.postgres import PostgresHook

    dag_run = context["dag_run"]
    PostgresHook(postgres_conn_id=CONN_ID).run(
        """
        UPDATE qualite.execution
        SET statut = 'echec', date_fin = CURRENT_TIMESTAMP
        WHERE id_execution = %s;
        """,
        parameters=(f"{dag_run.dag_id}__{dag_run.run_id}",),
    )
