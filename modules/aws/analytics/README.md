# Analytics modules

From raw data to reports and search. [`pipeline`](pipeline/README.md) connects the steps: land, bronze, silver, gold, query.

| Module | Service | What it does |
| --- | --- | --- |
| [`kinesis`](kinesis/README.md) | Kinesis | A stream of live data that several apps read, each at its own pace, also from other accounts |
| [`firehose`](firehose/README.md) | Data Firehose | Collects live records and delivers them to S3, Iceberg tables, Redshift, OpenSearch, Splunk or an HTTPS address, without own code |
| [`pipeline`](pipeline/README.md) | Step Functions, EventBridge, Athena | Connects functions, jobs and SQL to one pipeline with stages, triggers and a query section |
| [`glue`](glue/README.md) | Glue | Spark jobs that extract, clean and join data, crawlers, connections, the list of tables, quality rules, triggers and schemas |
| [`athena`](athena/README.md) | Athena | SQL on files in S3, Glue tables and S3 Tables, with a limit for each query, saved queries and policies for users |
| [`lake-formation`](lake-formation/README.md) | Lake Formation | Who may see which table, column or row of a data lake, by name or by tag, also for other accounts |
| [`redshift`](redshift/README.md) | Redshift | A data warehouse for reports, serverless or with nodes that you choose |
| [`opensearch/domain`](opensearch/domain/README.md) | OpenSearch Service | Search, logs and vectors on servers that you choose, with dashboards. **Has a fixed price per hour** |
| [`opensearch/serverless`](opensearch/serverless/README.md) | OpenSearch Serverless | Search, logs and vectors without servers, with the index for a knowledge base. No compute cost without load |
| [`opensearch/ingestion`](opensearch/ingestion/README.md) | OpenSearch Ingestion | Collects, changes and loads records into OpenSearch and S3. **Has a price by the hour, also without records** |

## Which one

| You need | Take |
| --- | --- |
| SQL on files, now and then | `athena` with tables in [`storage/s3/table`](../storage/s3/table/README.md) |
| Reports for many people all day | `redshift` |
| Search in texts, logs or vectors | `opensearch/serverless`. With an even load all day `opensearch/domain` |
| To clean, join and sum up data | `glue`. For less than 15 minutes of work also [`compute/lambda`](../compute/lambda/README.md) |
| Records into a bucket, without code | `firehose` |
| Records that several apps read | `kinesis` |
| All steps in the right order | `pipeline` |
| Who may see which table, column or row | `lake-formation` |
| Tables of another account or Region | `linked_databases` of `glue`, after the owner shared them with `lake-formation` |

## How they fit together

```mermaid
flowchart LR
  apps[Apps] --> kinesis --> firehose --> landing[storage/s3/standard]
  sources[Databases, files, APIs] --> glue
  landing --> glue --> tables[storage/s3/table: bronze, silver, gold]
  tables --> athena
  tables --> redshift
  tables --> ingestion[opensearch/ingestion] --> search[opensearch]
  pipeline -.->|starts| glue
  pipeline -.->|asks| athena
  lake[lake-formation] -.->|guards| tables
```

**Order:** `account-settings/data-catalog` once for each account, then the buckets and tables, then `glue`, then `pipeline`, then who reads.

## What to share

One set for each environment: `redshift` and `opensearch/domain` serve several teams. Jobs and tables belong to a data domain, such as orders.
Scripts, tables and checks are the same in every environment, and only the amount of data differs. Never copy personal data to a lower one.
