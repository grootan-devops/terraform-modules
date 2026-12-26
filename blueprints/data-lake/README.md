# Data lake blueprint

Files come in, two jobs clean them, and people ask questions with SQL. The data goes through the layers landing, bronze, silver and gold.
**Nothing runs and almost nothing costs money between two runs.** A failed run sends a message.

```mermaid
flowchart LR
  app((App or scraper)) -->|loader_policy_json| landing
  subgraph data[data layer]
    landing["storage/s3/standard: landing/"]
    subgraph lake["storage/s3/table"]
      bronze --- silver --- gold
    end
    topic["integration/sns: alarms"]
  end
  subgraph jobs[jobs layer]
    pipeline["analytics/pipeline"] --> j1["analytics/glue: bronze"] --> j2["analytics/glue: silver"] --> sql["Athena: gold"]
  end
  landing --> j1 --> bronze
  j2 --> silver
  sql --> gold
  people((People)) -->|query_user_policy_json| gold
```

| Layer of the data | What is in it |
| --- | --- |
| `landing/` | Files as they came. Deleted after some days |
| bronze | The same rows as a table, with the time of loading |
| silver | Clean, without copies, checked. Bad rows are in `quarantine/` |
| gold | Sums and numbers that a report shows |

Each layer of the project has its own KMS key and its own state.

## Start

You need an AWS account. In each account and Region **once**, before the first apply:
[`account-settings/s3`](../../modules/aws/account-settings/s3/README.md) with `s3_tables_catalog = { create = true }`, and
[`account-settings/data-catalog`](../../modules/aws/account-settings/data-catalog/README.md). The blueprint [`account`](../account/README.md)
has both, with `data_lake = true`.

1. Make the project with [`new.py`](../new.py), and set the values that it lists. The tables, the SQL for gold and the time are in
   `project.hcl`: they are the same everywhere.
2. `cd envs/dev/data && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account.
3. Write `bronze.py` and `silver.py`, and copy them to `code/` in the bucket of the output `files`. How a script reads and writes the
   layers: [`analytics/glue`](../../modules/aws/analytics/glue/README.md#bronze-silver-and-gold-in-s3-tables).
4. `cd ../jobs && terragrunt apply`.
5. Put a file into `landing/` and start a run: `aws stepfunctions start-execution --state-machine-arn <pipeline_arn>`.

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl),
[prod](envs/prod/env.hcl). That is the size of the jobs, how much a query may read, how long files, logs and old states of tables stay,
alarms, and whether it starts by itself (not in dev). **The same everywhere:** scripts, tables, SQL, encryption and rights.

**Never copy personal data of prod to another environment.** Make a small file with invented rows for dev and uat.

## More

| You need | Add |
| --- | --- |
| Rights for single columns or rows | [`analytics/lake-formation`](../../modules/aws/analytics/lake-formation/README.md) |
| Live events in place of files | [`analytics/firehose`](../../modules/aws/analytics/firehose/README.md) into `landing/` or bronze |
| A scraper or a call of an API | A stage with [`compute/lambda`](../../modules/aws/compute/lambda/README.md) before bronze |
| Reports for many people all day | [`analytics/redshift`](../../modules/aws/analytics/redshift/README.md) on gold |

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers.
