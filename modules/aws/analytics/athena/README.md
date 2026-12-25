# Amazon Athena Module

A place to run SQL on files in S3, on tables of the Glue catalog and on S3 Tables, without a server. One call makes one workgroup with its limits, saved queries, alarms and the IAM policies for the people and apps that use it.

With only the required inputs you get a workgroup whose settings nobody can change from outside, that stops each query at 100 GB, and that keeps the results encrypted for 24 hours without a bucket.

### Architecture & Managed Resources

```mermaid
flowchart LR
  user[security/iam/role] -->|user_policy_json, writer_policy_json| group["aws_athena_workgroup.this"]
  key[security/kms] -->|kms_key_arn| group
  bucket[storage/s3/standard] -->|results| group
  group --> saved["aws_athena_named_query.this[name]"]
  group --> prepared["aws_athena_prepared_statement.this[name]"]
  catalogs[data_catalogs] --> catalog["aws_athena_data_catalog.this[name]"]
  data[Glue databases, storage/s3/table, files in S3] -->|access| user
  group --> capacity["aws_cloudcontrolapi_resource.capacity"]
  group --> alarms[module.alarms]
  group --> alerts["aws_cloudwatch_event_rule.alert[label]"] --> sns[integration/sns]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_athena_workgroup.this` | Always | `max_scan_gb`, `results`, `encryption`, `engine_version`, `identity_center`, `enabled` |
| `aws_athena_named_query.this["<name>"]` | One per entry | `saved_queries` |
| `aws_athena_prepared_statement.this["<name>"]` | One per entry | `prepared_statements` |
| `aws_athena_data_catalog.this["<name>"]` | One per entry | `data_catalogs` |
| `aws_cloudcontrolapi_resource.capacity[0]` | Off | `capacity` |
| `aws_cloudwatch_event_rule.alert["<label>"]`, `aws_cloudwatch_event_target.alert["<label>"]` | One per entry | `alerts` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |
| `terraform_data.identity_center` | Always | Makes a new workgroup when `identity_center` changes |

It makes no database and no table: `analytics/glue` and `storage/s3/table` do.

#### Choosing inputs

| You need | Use |
| --- | --- |
| One workgroup for each team or app | One call each. Limits, rights, alarms and costs are then apart |
| Lower costs by mistake | A lower `max_scan_gb`, and the alarm `scanned_gb` |
| Results for longer than 24 hours, or the reuse of old results | `results` with your bucket |
| SQL that writes tables, such as gold tables of a pipeline | `writer_policy_json`. For S3 Tables see [below](#writing-to-s3-tables) |
| Another database, such as MySQL or DynamoDB, in SQL | A connector function and `data_catalogs[*].function_arn` |
| Tables of another account | `data_catalogs[*].glue_catalog_id`, and `access.databases[*].account_id` |
| Queries that must start at once, or very many | `capacity`. **It has a fixed price per hour** |
| Stop everything now | `enabled = false` |

#### Where the results go

| | `results = null` (default) | `results = { bucket_arn }` |
| --- | --- | --- |
| Kept for | 24 hours, then AWS deletes them | As long as your bucket keeps them. Set `retention` of `storage/s3/standard` |
| Price | None | S3 storage |
| Who may read them | Who has `user_policy_json` | The same, and who may read the bucket |
| Reuse of old results | No | Yes |
| Files above 200 MB from the console | No: write them with `UNLOAD` | Yes |

A query that was stopped can leave parts in your bucket. `storage/s3/standard` removes unfinished uploads by itself.

#### Rights

Nobody gets access by itself. Attach one of the two policies to a role with `inline_policies` of `security/iam/role`:

- **`user_policy_json`:** run queries in this workgroup, see its saved queries and results, and read what `access` names.
- **`writer_policy_json`:** the same, and create tables, add rows and write files there. It deletes no table and no database.

Both leave out saving queries in the console: saved queries come from `saved_queries`.

| Data | In `access` | What the policy allows |
| --- | --- | --- |
| Table of the Glue catalog | `databases`, and `buckets` for its files | `glue:Get*` for the table, `s3:GetObject` for the prefix |
| S3 Tables, with IAM (default) | `table_buckets` | `glue:Get*` below `catalog/s3tablescatalog/<bucket>`, and `s3tables:Get*` |
| S3 Tables, with Lake Formation | `table_buckets` and `lake_formation = true` | `glue:Get*` and `lakeformation:GetDataAccess`. Lake Formation decides the rest |
| Encrypted files | `kms_key_arn` of the entry | `kms:Decrypt`, only through S3 |
| Connector | `data_catalogs[*].function_arn` | `lambda:InvokeFunction`. Add the bucket where the connector writes big answers to `access.buckets` |

- **S3 Tables need the catalog of the account first:** `s3_tables_catalog` of [`account-settings/s3`](../../account-settings/s3/README.md#s3-tables-catalog). `lake_formation` here must match the mode there.
- **With `namespaces` the limit is in the Glue catalog only.** S3 Tables itself has no names in its ARNs, so the policy allows the tables of the whole bucket there. For a hard limit use a bucket for each team, or Lake Formation.
- For a table in Lake Formation with files in S3, leave the bucket out of `access.buckets`, or the role can read the files without Lake Formation.
- `access` does not check that a database or bucket exists.

In SQL a table bucket is `"s3tablescatalog/<bucket>"."<namespace>"."<table>"`.

#### Writing to S3 Tables

**With an own results bucket and `customer_key`, AWS refuses `INSERT`, `UPDATE`, `DELETE` and `MERGE` on S3 Tables.** The same with `requester_pays`. For a workgroup that writes there use `encryption = "aws_key"`: this is only for the results, the table bucket keeps its own key. The AWS page speaks of workgroups with KMS encryption, and does not say if managed results with your key count too. This is not confirmed, so take `aws_key` there as well until the sandbox test has shown it.

#### Own computers (`capacity`)

| | Off (default) | `capacity` |
| --- | --- | --- |
| You pay for | The data that is read | The computers, for each minute from the apply until they are removed, also without queries |
| Limit | Queries of the account that run at once | What fits: a small query takes 4 DPUs, a big one up to 124 |

- One reservation can serve up to 20 workgroups: list them in `other_workgroups` of **one** call. A workgroup belongs to one reservation only.
- A query that needs more than `dpus` fails. AWS gives no guarantee that the computers are free, and it can take 30 minutes.
- The provider's own resource has no link to a workgroup and starts at 24 DPUs, so the module uses `aws_cloudcontrolapi_resource`.
- It does not exist in Tel Aviv, UAE, Bahrain and New Zealand.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Not supported by AWS. Let the other account assume a role with `user_policy_json` |
| Create it in another Region | `providers = { aws = aws.<alias> }`. The key must be there too |
| Copy it to other Regions | Not needed: it holds no data. Call the module there again |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Data sources of the type `FEDERATED`, where AWS runs the connector ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/41050)) | Console, "Create data source" | A connector function with `function_arn` |

#### Not covered

| Left out | Reason |
| --- | --- |
| Engine DuckDB | Still a preview of AWS |
| Spark workgroups and their logs | `analytics/glue` runs Spark, with the newest versions. Athena for Spark needs SageMaker Unified Studio or an own client |
| `aws_athena_database` | Databases belong to `analytics/glue` |
| Own Hive metastore (`HIVE`) | For old Hadoop clusters. Use the Glue catalog |
| Client-side encryption (`CSE_KMS`), ACLs for results | Every reader needs a special client, and AWS recommends to keep ACLs off |
| Settings that a client may change | `enforce_workgroup_configuration` is always on, or a client could switch the encryption off |

#### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `application`, `environment`, `name`, `identity_center` | A new workgroup. **AWS refuses to delete the old one while it has a history or saved queries**, so the apply stops. Set `force_destroy = true` and apply before the change |
| `saved_queries` | The saved query is made again with a new ID |
| Name of an entry in `prepared_statements` or `data_catalogs` | Made again |
| `results`, `encryption`, `kms_key_arn` | In place. Results that exist stay where and how they are |
| All other inputs | In place |

### Security & Compliance Guardrails

- Clients cannot change the place, the encryption or the limits.
- The policies name single tables, buckets and prefixes. `"*"` is used only for `athena:ListDataCatalogs`, `athena:ListEngineVersions`, `athena:ListWorkGroups` and `lakeformation:GetDataAccess`, which have no resource.
- With an own bucket the policy opens only the folder of this workgroup, and AWS checks the owner of the bucket at each query.
- Trivy rule AWS-0006 is skipped on the workgroup. It looks only at the encryption of an own results bucket. Managed results are always encrypted, and an own bucket always gets `SSE_KMS` or `SSE_S3`; the unit tests check both.
- Use `prepared_statements` for values that come from users, so that they cannot change the SQL.

#### Key policy

With managed results the key must let Athena in. With `security/kms`:

```hcl
service_principals = {
  athena = {
    service         = "encryption.athena.amazonaws.com"
    actions         = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
    source_accounts = ["111122223333"]
    source_arns     = ["arn:aws:athena:eu-west-1:111122223333:workgroup/shop-prod-*"]
  }
}
```

An own bucket needs no such statement. The role that queries also uses the key; both policies have these rights.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | `force_destroy = false`: AWS refuses to delete a workgroup with queries. Tables and files are never deleted |
| Backup | Nothing to back up: queries are in the code, the data is in S3 |
| Encryption | Results with your key by default. `encryption = "aws_key"` uses a key of AWS |
| Encryption in transit | Always, by AWS |
| Logging | Athena has no log. Each query with its SQL is in the history for 45 days and as a call in CloudTrail |
| Alarms and alerts | Off. See [Alarms and alerts](#alarms-and-alerts) |
| IAM | Two policies for your roles. The module makes no role |
| Public access | None |
| High availability | Regional by AWS |
| Secrets | None |
| Cost | By TB that queries read, at least 10 MB each: [prices](https://aws.amazon.com/athena/pricing/). `max_scan_gb` stops a query, and you pay for what it read until then. `capacity` has a fixed price |

#### Alarms and alerts

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `failed_queries` | 10 in 5 minutes | Look at the recent queries. Wrong SQL of people counts too, so raise it for analysts |
| `queue_seconds` | A query waited 60 seconds, for 15 minutes | Fewer queries at once, a higher quota, or `capacity` |
| `scanned_gb` | Only with an entry in `thresholds`: GB of all queries in one hour | Look for a query without a filter on a partition |

`alerts` sends a message for each query that ended as `failed`, `cancelled` or `succeeded`. A query that `max_scan_gb` stopped is `cancelled`. AWS sends these events without a guarantee.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: Athena is on none of the AWS lists of ending services, engine version 3 is the newest one, and no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "athena" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "analysts"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  access = {
    databases = { sales = { name = "sales" } }
    buckets   = { sales = { arn = "arn:aws:s3:::shop-dev-sales" } }
  }
}
```

### Complete Production Example

A table bucket, a role for people and one for a pipeline, saved queries, other catalogs, own computers and alarms. A second workgroup is for people of IAM Identity Center, with results in an own bucket.

These cannot be combined: `aws_key` and `kms_key_arn`; `identity_center` without `results`; `glue_catalog_id` and `function_arn` in one entry. **`capacity` costs money all the time: leave it out unless you need it.**

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "analytics"

  service_principals = {
    athena = {
      service         = "encryption.athena.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:athena:eu-west-1:111122223333:workgroup/shop-prod-*"]
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake/*"] },
      ]
    }

    alerts-topic = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:eu-west-1:111122223333:shop-prod-analytics"] },
      ]
    }
  }
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn
  namespaces  = { gold = {} }
}

module "results" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "query-results"
  kms_key_arn = module.kms.arn
  versioning  = false
  retention   = { delete_after_days = 30 }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "analytics"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "analyst_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "analyst"
  trusted_principals = { people = { arns = ["arn:aws:iam::111122223333:role/people"] } }
  inline_policies    = { query = { json = module.athena.user_policy_json } }
}

module "pipeline_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "pipeline"
  trusted_services = ["states.amazonaws.com"]
  inline_policies  = { query = { json = module.athena.writer_policy_json } }
}

module "studio_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "athena-studio"
  trusted_services = ["athena.amazonaws.com"]
}

module "athena" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "analysts"
  tags           = { Team = "data" }
  enabled        = true
  force_destroy  = false
  encryption     = "customer_key"
  kms_key_arn    = module.kms.arn
  max_scan_gb    = 50
  engine_version = "AUTO"
  requester_pays = false

  saved_queries = {
    "daily sales" = {
      database    = "sales"
      query       = "SELECT day, sum(amount) AS amount FROM orders GROUP BY day ORDER BY day DESC LIMIT 30"
      description = "Sales of the last 30 days."
    }
  }

  prepared_statements = {
    orders_of_customer = {
      query       = "SELECT * FROM sales.orders WHERE customer_id = ?"
      description = "All orders of one customer."
    }
  }

  data_catalogs = {
    lake    = { glue_catalog_id = "111122223333:s3tablescatalog/shop-prod-lake", description = "Short name of the table bucket." }
    partner = { glue_catalog_id = "444455556666" }
    crm     = { function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:athena-crm" }
  }

  access = {
    databases = {
      sales   = { name = "sales", tables = ["orders", "stg_*"] }
      partner = { name = "prices", account_id = "444455556666" }
    }
    table_buckets = {
      lake = { arn = module.lake.arn, namespaces = ["gold"], kms_key_arn = module.kms.arn }
    }
    buckets = {
      sales = { arn = "arn:aws:s3:::shop-prod-sales", prefix = "orders/", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }
    }
  }

  capacity = { dpus = 24, other_workgroups = ["shop-prod-reports"] }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["queue_seconds"]
    thresholds    = { failed_queries = 20, scanned_gb = 1000 }
  }

  alerts = {
    stopped = { sns_topic_arn = module.alerts.arn, events = ["cancelled"], enabled = true }
  }
}

module "athena_studio" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "studio"
  encryption     = "aws_key"
  engine_version = "Athena engine version 3"

  results = {
    bucket_arn = module.results.ready.arn
    prefix     = "studio/"
    account_id = "111122223333"
  }

  identity_center = {
    instance_arn  = "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    role          = { arn = module.studio_role.arn }
    access_grants = true
  }

  access = {
    table_buckets  = { lake = { arn = module.lake.arn } }
    lake_formation = true
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new workgroup. AWS refuses to delete the old one while it has queries, unless force_destroy is true. | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of the name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new workgroup. AWS refuses to delete the old one while it has queries, unless force_destroy is true. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `enabled` | Let the workgroup run queries. false stops new queries, such as when costs run away, and keeps everything else. | `bool` | `true` | No |
| `force_destroy` | Delete the workgroup also when it has saved queries or a history of queries. false (default) lets AWS refuse it. The data and the tables are never deleted. | `bool` | `false` | No |
| `encryption` | Encryption of the query results: customer_key uses kms_key_arn, aws_key uses a key of AWS. With customer_key and an own results bucket Athena cannot write to S3 Tables: use aws_key for a workgroup that writes there. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key for the query results, in the same Region. Needed with encryption customer_key. Its key policy must allow encryption.athena.amazonaws.com, see the README. Create it with security/kms. | `string` | `null` | With `customer_key` |
| `max_scan_gb` | Most data that one query may read, in GB (1 GB = 1073741824 bytes). Athena stops the query there, and you pay for what it read. 100 by default. Null sets no limit. | `number` | `100` | No |
| `engine_version` | AUTO (default) lets AWS move the workgroup to a newer engine when its queries fit, or "Athena engine version 3", the newest one, to stay on it. | `string` | `"AUTO"` | No |
| `requester_pays` | Let queries read buckets whose owner lets the reader pay (Requester Pays). Athena then cannot write to S3 Tables. | `bool` | `false` | No |
| `results` | Own bucket for the query results: bucket_arn, prefix (<name of the workgroup>/ by default) with / at the end, and account_id of its owner (this account). Null (default): AWS keeps the results for 24 hours at no cost, without a bucket. Take an own bucket to keep results longer, to use old results again, or with identity_center. | `object({...})` | `null` | No |
| `identity_center` | Let people of IAM Identity Center query with their own identity, from EMR Studio or SageMaker Unified Studio, not from the Athena console. instance_arn of Identity Center, role = { arn } that Athena uses for them, and access_grants = true to write each result with S3 Access Grants into a folder of the user. Needs results. A change makes a new workgroup. | `object({...})` | `null` | No |
| `saved_queries` | Queries that everybody in the workgroup finds in the console, by name: database, query (SQL, such as file("daily_sales.sql")) and description. A change makes the saved query again with a new ID. | `map(object({...}))` | `{}` | No |
| `prepared_statements` | Queries with ? for values that the caller gives, by name: query and description. An app or person runs them with EXECUTE <name> USING <values>, so that values cannot change the SQL. | `map(object({...}))` | `{}` | No |
| `data_catalogs` | More places to query, by the name that you write in SQL. The name must be new in the whole account and Region. Exactly one of glue_catalog_id, the account ID of a Glue catalog of another account, or <account ID>:s3tablescatalog/<bucket> for a short name of a table bucket, and function_arn, the Lambda function of a connector for another database. description is optional. | `map(object({...}))` | `{}` | No |
| `access` | What user_policy_json and writer_policy_json allow, by your own labels. databases of the Glue catalog: name, tables (all) and account_id (this account). table_buckets of S3 Tables: arn, namespaces (all) and kms_key_arn. buckets with the files of the databases: arn, prefix (all) and kms_key_arn. lake_formation = true when Lake Formation decides about the table buckets: the policies then ask it for access in place of the rights on S3 Tables. This input only writes the policies. It gives nobody access by itself. | `object({...})` | `{}` | No |
| `capacity` | Own computers for the queries, for a fixed price per hour, in place of a price for the data that is read: dpus, 4 to 1000, and other_workgroups, up to 19 names of workgroups that share them. Null (default) is off. **You pay from the apply until it is removed, also without queries.** | `object({...})` | `null` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys: failed_queries (10 in 5 minutes), queue_seconds (60, a query waited that long, for 15 minutes), and scanned_gb, all queries together in one hour, which exists only with an entry in thresholds. | `object({...})` | `{}` | No |
| `alerts` | A message for each query that ends, by your own label, to an SNS topic, off by default. events: failed and cancelled (default, also when max_scan_gb stopped it) and succeeded. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the workgroup, which is its ID in Athena. | No |
| `arn` | ARN of the workgroup, for policies of roles. | No |
| `name` | Name of the workgroup, for steps of integration/step-functions, drivers and dashboards. With capacity it is ready when the own computers are. | No |
| `user_policy_json` | IAM policy for a role that runs queries in this workgroup, reads the results and reads what access names. Attach it with inline_policies of security/iam/role. | No |
| `writer_policy_json` | IAM policy for a role that also writes with SQL (CREATE TABLE AS, INSERT, MERGE) to what access names, such as a pipeline. It includes what user_policy_json allows. | No |
| `saved_query_ids` | Name of each saved query to its ID, for apps that start it with GetNamedQuery. | No |
| `data_catalog_arns` | Name of each entry of data_catalogs to its ARN, for policies of roles. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| `Bytes scanned limit was exceeded` | The query read more than `max_scan_gb` | Filter on a partition, read fewer columns, or raise the limit |
| `WorkGroup ... is not empty` on a destroy | It has queries | `force_destroy = true`, apply, destroy |
| `Insufficient permissions` or `Access Denied` on a table | The table, its files or its key are not in `access`, or Lake Formation says no | [Rights](#rights) |
| A write to S3 Tables fails | KMS or `requester_pays` in the workgroup | [Writing to S3 Tables](#writing-to-s3-tables) |
| A query fails with an error about the key | The key policy does not allow `encryption.athena.amazonaws.com` | [Key policy](#key-policy) |
| `TooManyRequestsException` | Too many queries at once in the account | Service Quotas, or `capacity` |
| The apply of a data catalog fails | The name exists already in the account | Another name, or import it |

With `identity_center` you also must give people access to the workgroup in IAM Identity Center, connect Lake Formation to it, and make the role with the rights and the trust that [AWS lists](https://docs.aws.amazon.com/athena/latest/ug/workgroups-identity-center.html). The IAM policies of this module do not work for such a workgroup.

[Quotas](https://docs.aws.amazon.com/athena/latest/ug/service-limits.html): 1,000 workgroups in a Region, 1,000 prepared statements in a workgroup, and a number of queries at once that differs by Region.

### Sandbox test

`tests/sandbox` makes a key, a bucket and a workgroup, moves the results to the bucket and back. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_account_id=<account ID>`.
- It makes no `capacity`, because that costs money, and no `identity_center`.
- It runs no query, so it does not test the policies.
- The key stays in "Pending deletion" for 7 days.

## AWS References

- Managed results: https://docs.aws.amazon.com/athena/latest/ug/managed-results.html
- Limits for data: https://docs.aws.amazon.com/athena/latest/ug/workgroups-setting-control-limits-cloudwatch.html
- S3 Tables: https://docs.aws.amazon.com/athena/latest/ug/gdc-register-s3-table-bucket-cat.html
- Policies: https://docs.aws.amazon.com/athena/latest/ug/example-policies-workgroup.html
- Rights on tables: https://docs.aws.amazon.com/athena/latest/ug/fine-grained-access-to-glue-resources.html
- Own computers: https://docs.aws.amazon.com/athena/latest/ug/capacity-management.html
- Metrics: https://docs.aws.amazon.com/athena/latest/ug/query-metrics-viewing.html
- Events: https://docs.aws.amazon.com/athena/latest/ug/athena-events.html
