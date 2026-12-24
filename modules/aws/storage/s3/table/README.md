# AWS S3 Tables Module

Creates an S3 table bucket, its namespaces and its Apache Iceberg tables, their policies and the replication to other
table buckets. A table bucket stores tables that Athena, Redshift, EMR and Spark query with SQL. AWS compacts the files
and removes old snapshots by itself.

With only the required inputs you get an empty table bucket, encrypted with your KMS key, with the AWS maintenance
defaults. Add `namespaces` and `tables`.

> **Deleting a table is permanent.** AWS has no deletion protection and no undo for tables. Removing or renaming a key
> of `tables`, changing the encryption of a table, or changing `application`, `environment` or `name` makes Terraform
> delete tables with all their data. `force_destroy = false` does not stop this. See
> [Lifecycle and Recreation](#lifecycle-and-recreation).

### Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| bucket["aws_s3tables_table_bucket.this[0]"]
  existing[existing_table_bucket] --> ns
  bucket -->|table_bucket_arn| ns["aws_s3tables_namespace.this[key]"]
  ns -->|namespace| table["aws_s3tables_table.this[key]"]
  tablesin[tables] --> table
  table -->|name, namespace| tpolicy["aws_s3tables_table_policy.this[key]"]
  statements[policy_statements, replication_sources] --> bpolicy["aws_s3tables_table_bucket_policy.this[0]"]
  bucket --> bpolicy
  rep[replication] --> role["module.replication_role[0]"]
  role -->|role| brep["aws_s3tables_table_bucket_replication.this[0]"]
  role -->|role| trep["aws_s3tables_table_replication.this[key]"]
  table -->|table_arn| trep
  brep -->|destination_table_bucket_arn| target[Table bucket of another call]
  trep -->|destination_table_bucket_arn| target
  alarmsin[alarms] --> alarm["module.alarms"]
  alertsin[alerts] --> alert["aws_cloudwatch_event_rule.alert[label]"]
  alarm -->|alarm_actions| topic[Your SNS topic]
  alert -->|"aws_cloudwatch_event_target.alert[label]"| topic
  bucket -->|reader_policy_json, writer_policy_json| app[security/iam/role of your app]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_s3tables_table_bucket.this[0]` | Without `existing_table_bucket` | `application`, `environment`, `name`, `encryption`, `kms_key_arn`, `force_destroy`, `unreferenced_file_removal` |
| `aws_s3tables_namespace.this["<key>"]` | One per entry | `namespaces` |
| `aws_s3tables_table.this["<key>"]` | One per entry | `tables` |
| `aws_s3tables_table_bucket_policy.this[0]` | With statements or sources | `policy_statements`, `replication_sources` |
| `aws_s3tables_table_policy.this["<key>"]` | One per table with statements | `tables[*].policy_statements` |
| `module.replication_role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | With `replication` and no `replication.role` | `replication` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_s3tables_table_bucket_replication.this[0]` | With a destination that has `all_tables` | `replication.destinations` |
| `aws_s3tables_table_replication.this["<key>"]` | One per table with `replicate_to` | `tables[*].replicate_to` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | One per table with `putrows`, when on | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and `aws_cloudwatch_event_target.alert["<label>"]` | One per entry | `alerts` |

The table bucket is named `<application>-<environment>-<name>`. A namespace and a table are named `name`, or their key.
The replication role is `<application>-<environment>-<name>-s3tables-replication-<region>`.

#### Choosing inputs

| You need | Use |
| --- | --- |
| A table bucket with its namespaces and tables | `namespaces`, `tables` |
| Another team or stack to add tables to the bucket | That call sets `existing_table_bucket = { arn }` |
| No key to manage | `encryption = "aws_key"` |
| One table with its own key | `tables[*].encryption = "customer_key"` and `kms_key_arn` |
| Rows written directly with PutRows | `tables[*].putrows = true` and a `schema` |
| A copy of every table in another bucket or Region | `replication.destinations[*].all_tables = true` |
| A copy of single tables | `tables[*].replicate_to` |
| An app that queries | `reader_policy_json` on its role |
| An app or engine that writes and creates tables | `writer_policy_json` on its role. It cannot delete or rename |
| Access from another account | `policy_statements` or `tables[*].policy_statements` |
| Athena, Redshift and EMR to see the bucket | [`account-settings/s3`](../../../account-settings/s3/README.md), see [Query the tables](#query-the-tables) |

With `existing_table_bucket` the call owns only its namespaces and tables, with their table policies, table replication
and alarms. These belong to the call that owns the bucket and fail at plan: `force_destroy`,
`unreferenced_file_removal`, `policy_statements`, `replication_sources`, `alerts` and `all_tables`. `encryption` and
`kms_key_arn` then say how that bucket is encrypted, so that the reader and writer policies name its key. A new table
without its own `encryption` takes the default of the bucket.

#### When a table belongs in Terraform

In normal use the engine creates tables: Athena `CREATE TABLE`, Spark or Glue. Only they can set partitions, sort order
and nested types.

| Put a table in `tables` when | Leave it to the engine when |
| --- | --- |
| It is a fixed contract that must exist before any data, such as a PutRows target | A pipeline or an analyst creates it and changes it |
| A producer writes to it but cannot create tables | It needs partitions, a sort order or nested columns from the start |
| It needs its own key, table policy or replication | None of these |

**Terraform creates a table once.** `schema` and `properties` are used when the table is created. Later changes to
columns come from Athena or Spark. The module ignores changes to them (`ignore_changes` on `metadata`), so an edit in
Terraform never deletes a table, and a change made by an engine is not reverted. The code then no longer shows the
current columns.

To bring a table that an engine made under Terraform, import it. Give the same namespace and name, and check the plan:
the module then sets its maintenance settings and tags.

```hcl
import {
  to = module.lake.aws_s3tables_table.this["orders"]
  id = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake;sales;orders"
}
```

#### Replace a table on purpose

This deletes all rows of the table, for good. The new table gets the `schema` of the code.

1. Copy the data that you need, for example with `CREATE TABLE ... AS SELECT` in Athena.
2. Stop the writers.
3. `terraform apply -replace='module.lake.aws_s3tables_table.this["orders"]'`
4. Load the data and start the writers again.

#### Query the tables

Athena, Redshift and EMR see table buckets through the Glue catalog `s3tablescatalog`, which exists once per account and
Region. This module does not create it:
[`account-settings/s3`](../../../account-settings/s3/README.md) does, with `s3_tables_catalog = { create = true }`.
In Athena the catalog is then `s3tablescatalog/<name>`, and the database is the namespace. A role that queries also
needs Glue permissions on that catalog. With Lake Formation, its role must be in the key policy.

#### Replication

S3 Tables copies data, schema and snapshots. It creates the namespaces and tables in the target itself, and the
replicas are **read only**: never list them in `tables` of the target. Replicas have no compaction. Tables with Iceberg
tags or branches are not replicated, and neither is an upgrade from Iceberg V2 to V3.

| Where the target is | What to do | Applies |
| --- | --- | --- |
| Same account, same or other Region | A second call for the target bucket (provider of its Region), and `replication` on the source. No bucket policy | One |
| Another account, one configuration | As above, plus `replication_sources` on the target and a statement in the target key, as in the [complete example](#complete-production-example) | One |
| Another account, two stacks | 1. Target: key, bucket, `replication_sources`. 2. Source: `replication` | Two |

The source role does not have to exist when the target is applied: the bucket policy and the key statement name the
source account, limited with `aws:PrincipalArn` to the role. Its ARN is
`arn:aws:iam::<account>:role/<application>-<environment>-<name>-s3tables-replication-<region>` (a name above 64
characters is shortened, so then take the output `replication_role_arn`). This pattern has not run against AWS yet. If
the source is applied before the target is ready, the status is `FAILED` until the permissions exist, and AWS tries
again by itself.

`replication` needs at least one destination with `all_tables` or a table that names it. A table with `replicate_to`
has its own configuration, which **replaces** the bucket one for that table: list every destination it needs. AWS
allows 5 destinations.

The role of the module may use the keys that this call names. A table of another call or of an engine with its own key
needs a policy for that key in `replication.managed_policy_arns`. The same is true for the reader and writer policies.

**No alarm for replication.** AWS publishes replication metrics only when each destination turns them on, and the
provider cannot. Look at the status of a table instead:

```bash
aws s3tables get-table-replication-status --table-arn <table_arn> --region <source region>
```

It shows `PENDING`, `COMPLETED` or `FAILED` with a message for each destination.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. Tables cannot be managed across accounts: AWS does not allow `GetTableEncryption` from another account, and Terraform reads it for every table. Use a provider that assumes a role in the account of the bucket |
| Use it from another account | `policy_statements`, `tables[*].policy_statements`, and a key statement. That account also needs its own IAM policy |
| Create it in another Region | One call for each Region, with a provider of that Region |
| Copy it to other Regions | `replication`, also to other accounts. See [Replication](#replication) |

#### Argument coverage

Every argument of the S3 Tables resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `..._table_bucket` | `name` | Built from the name |
| | `encryption_configuration` | `encryption`, `kms_key_arn` |
| | `force_destroy`, `maintenance_configuration` | `force_destroy`, `unreferenced_file_removal` |
| `..._namespace` | `namespace`, `table_bucket_arn` | `namespaces`, the bucket |
| `..._table` | `name`, `namespace` | `tables[*].name`, `.namespace` |
| | `format` | Always `ICEBERG` |
| | `metadata` | `tables[*].schema`, `.properties`, at creation only |
| | `encryption_configuration` | `tables[*].encryption`, `.kms_key_arn` |
| | `maintenance_configuration` | `tables[*].compaction`, `.snapshot_management` |
| `..._table_bucket_policy`, `..._table_policy` | `resource_policy` | `policy_statements`, `replication_sources`, `tables[*].policy_statements` |
| `..._replication` | `role`, `rule` | `replication`, `tables[*].replicate_to` |
| All | `tags` | `tags`, `tables[*].tags` |
| All | `region` | Not an input: the Region of the provider |

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Replication metrics | Console or `put-table-bucket-replication` with `metrics` | A later change of the replication by Terraform turns them off again |
| Request metrics of a table bucket | Console or `PutTableBucketMetricsConfiguration` | |
| Server access logging of a table bucket | Console or `PutTableBucketLogging` | Or log S3 Tables data events with `security/cloudtrail` |
| Intelligent-Tiering storage class | Console or `PutTableBucketStorageClass`; for one table only when it is created | |
| Compaction strategy (binpack, sort, z-order) | `put-table-maintenance-configuration` | `auto`, the AWS default, follows the sort order of the table |
| Partitions, sort order, nested columns | Athena or Spark `CREATE TABLE` or `ALTER TABLE` | Create such tables with the engine |
| Making a replica writable | Disassociate it from replication, console or API | One way only |

#### What Terraform does not show

- Columns and table properties that an engine changed.
- Namespaces and tables that engines or replication created.
- A table that somebody dropped and created again with the same name.
- A table whose own `encryption` you removed from the code: it keeps its key.

### Security & Compliance Guardrails

- **A table bucket is never public**, and `*` principals fail at plan.
- **Writers cannot delete or rename** namespaces or tables with `writer_policy_json`. They can still change or delete
  rows, and change columns: that is what committing to a table allows.
- Wrong inputs fail at plan, also table properties that would stop the maintenance of a table.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS for table buckets and tables. `force_destroy = false` (default) keeps a bucket that still has namespaces or tables of others. |
| Backup | S3 Tables is not on the AWS Backup feature list, so there is no `backup` input. Recovery: snapshots (120 hours by default), files kept 10 days after removal (only AWS Support can restore them), and replication. |
| Encryption | Always encrypted. `customer_key` (default) or `aws_key` (SSE-S3); AWS managed KMS keys are not supported. See [Key policy](#key-policy). |
| Encryption in transit | S3 Tables takes HTTPS only, TLS 1.2 or higher. There is nothing to set. |
| Logging | No log in this module. CloudTrail records the API calls; data events are a setting of the trail. |
| Alarms | Off by default: `alarms` for PutRows, `alerts` for changes. See [Alarms](#alarms). |
| IAM | One role, for replication, with only the actions AWS lists. It can be extended or replaced. |
| Public access | Not possible for table buckets: no input. |
| High availability | Regional, managed by AWS. A copy in another Region is `replication`, off by default. |
| Secrets | None. |
| Cost | Storage, requests and compaction. Snapshot and file removal keep storage small. Replication and alarms add cost. |

#### Key policy

With `encryption = "customer_key"`, the policy of the key must allow the following. `security/kms` allows the account
itself, so roles of the same account need only their IAM policy.

| Who | When | `kms:` actions | Condition `kms:EncryptionContext:aws:s3:arn` |
| --- | --- | --- | --- |
| `maintenance.s3tables.amazonaws.com` | Always, for the key of the bucket and of each table. **Without it AWS refuses to create the table** | `GenerateDataKey`, `Decrypt` | `<table bucket ARN>/*` |
| `putrows.s3tables.amazonaws.com` | Tables written with PutRows | `GenerateDataKey`, `Decrypt` | `<table bucket ARN>/table/*` |
| Replication, source key | With `replication`. It is the role, not a service principal | `GenerateDataKey`, `Decrypt` | In the role policy of the module |
| Replication, target key | With `replication`. A statement is needed only for another account | `GenerateDataKey`, `Decrypt`, `Encrypt` | In the role policy of the module |
| Roles that read or write, in another account | `policy_statements` | `GenerateDataKey`, `Decrypt` | |
| The Lake Formation role | With Lake Formation | `GenerateDataKey`, `Decrypt` | |

`metadata.s3.amazonaws.com` is not needed: it is for S3 Metadata tables, which are not in your table bucket. The
identity that runs Terraform needs `kms:DescribeKey`, and `s3tables:PutTableEncryption` for a table with its own key.

#### Alarms

Off by default. AWS publishes one metric here that needs no setting: `PutRowsCommitBlocked` in `AWS/S3/Tables`.

| Key | Fires when | Threshold |
| --- | --- | --- |
| `<table>_commit_blocked` | S3 Tables accepted rows of PutRows that it cannot commit, for example after a KMS key was disabled. Only for tables with `putrows = true` | 1 or more in 5 minutes |

AWS sends no value while commits work, so no data is good. The alarm asks with a Metrics Insights query for the bucket,
the namespace and the table. PutRows is not in every Region. Maintenance failures have no metric: use
`aws s3tables get-table-maintenance-job-status`.

#### Alerts

S3 Tables sends its API calls to EventBridge through CloudTrail, so **a CloudTrail trail must exist**
([`security/cloudtrail`](../../../security/cloudtrail/README.md)). Each entry of `alerts` sends the calls named in `events`
about this table bucket to an SNS topic, also failed and denied ones.

- Default events: `DeleteNamespace`, `DeleteTable`, `DeleteTableBucket`, `DeleteTableBucketEncryption`,
  `DeleteTableBucketPolicy`, `DeleteTablePolicy`, `PutTableBucketEncryption`,
  `PutTableBucketMaintenanceConfiguration`, `PutTableBucketPolicy`, `PutTableMaintenanceConfiguration`,
  `PutTablePolicy` and `RenameTable`.
- Add `UpdateTableMetadataLocation` to hear about each commit of data. That can be many messages.
- The topic must not be FIFO. Its policy and its key must allow `events.amazonaws.com`. In the key use only
  `aws:sns:topicArn` as the condition. CloudWatch alarms need `cloudwatch.amazonaws.com` in the key.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of
the resources was deprecated in the provider, and S3 Tables was on none of the AWS maintenance, sunset or shutdown
lists.

## Usage Examples

### Minimal Working Example

```hcl
module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "lake"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-4cde-8f01-1234567890ab"
}
```

### Complete Production Example

The source account creates a key, a topic and a table bucket with two namespaces and three tables. A second call adds
tables to the same bucket. A table bucket in another account and Region gets the replicas. Two roles query and write.

The account IDs, the role of the partner, the `audit` bucket and the two policies of the replication role are
placeholders.

These cannot be combined: `existing_table_bucket` with `force_destroy`, `unreferenced_file_removal`,
`policy_statements`, `replication_sources`, `alerts` or `all_tables`; `replication.role` with `managed_policy_arns` or
`permissions_boundary_arn`; `encryption = "aws_key"` with `kms_key_arn`.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "dr"
  region = "us-west-2"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  replication_role_arn = "arn:aws:iam::111122223333:role/shop-prod-lake-s3tables-replication-us-east-1"
  partner_role_arn     = "arn:aws:iam::444455556666:role/partner-analytics"
  topic_arn            = "arn:aws:sns:us-east-1:111122223333:shop-prod-lake-alerts"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"

  key_policy_statements = {
    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/*"] },
      ]
    }

    s3tables-putrows = {
      principals = { Service = ["putrows.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/*"] },
      ]
    }

    partner = {
      principals = { AWS = ["arn:aws:iam::444455556666:root"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "ArnEquals", variable = "aws:PrincipalArn", values = [local.partner_role_arn] },
      ]
    }

    topic = {
      principals = { Service = ["events.amazonaws.com", "sns.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = [local.topic_arn] },
      ]
    }

    alarms = {
      principals = { Service = ["cloudwatch.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
      ]
    }
  }
}

module "payments_kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "payments"

  key_policy_statements = {
    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/*"] },
      ]
    }
  }
}

module "dr_kms" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.dr }

  application = "shop"
  environment = "prod"
  name        = "lake-dr"

  key_policy_statements = {
    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:us-west-2:444455556666:bucket/shop-prod-lake-dr/*"] },
      ]
    }

    replication = {
      principals = { AWS = ["arn:aws:iam::111122223333:root"] }
      actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "ArnEquals", variable = "aws:PrincipalArn", values = [local.replication_role_arn] },
      ]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "lake_dr" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"
  providers = { aws = aws.dr }

  application = "shop"
  environment = "prod"
  name        = "lake-dr"
  kms_key_arn = module.dr_kms.arn

  replication_sources = {
    main = { role_arn = local.replication_role_arn }
  }
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  tags        = { Team = "data" }

  encryption    = "customer_key"
  kms_key_arn   = module.kms.arn
  force_destroy = false

  unreferenced_file_removal = {
    enabled           = true
    unreferenced_days = 3
    noncurrent_days   = 10
  }

  namespaces = {
    sales = {}
    web   = { name = "web_events" }
  }

  tables = {
    orders = {
      namespace = "sales"
      schema = [
        { name = "order_id", type = "long", required = true },
        { name = "placed_at", type = "timestamptz", required = true },
        { name = "total", type = "decimal(12,2)" },
      ]
      properties = { "write.parquet.compression-codec" = "zstd" }

      compaction          = { enabled = true, target_file_size_mb = 256 }
      snapshot_management = { enabled = true, min_snapshots_to_keep = 3, max_snapshot_age_hours = 168 }

      policy_statements = {
        Partner = {
          principals = [local.partner_role_arn]
          actions    = ["s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMetadataLocation"]
          conditions = [{ test = "StringEquals", variable = "aws:PrincipalAccount", values = ["444455556666"] }]
        }
      }

      tags = { Data = "orders" }
    }

    clicks = {
      namespace = "web"
      name      = "page_views"
      schema = [
        { name = "viewed_at", type = "timestamp", required = true },
        { name = "url", type = "string", required = true },
      ]
      putrows = true
    }

    payments = {
      namespace    = "sales"
      encryption   = "customer_key"
      kms_key_arn  = module.payments_kms.arn
      replicate_to = ["dr", "audit"]
    }
  }

  policy_statements = {
    PartnerBrowse = {
      principals = [local.partner_role_arn]
      actions    = ["s3tables:GetNamespace", "s3tables:GetTableBucket", "s3tables:ListNamespaces", "s3tables:ListTables"]
    }
  }

  replication = {
    destinations = {
      dr = {
        table_bucket_arn = module.lake_dr.arn
        kms_key_arn      = module.dr_kms.arn
        all_tables       = true
      }
      audit = {
        table_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-audit"
      }
    }
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-prod-replication-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { clicks_commit_blocked = 1 }
  }

  alerts = {
    changes = {
      sns_topic_arn = module.alerts.arn
    }
    commits = {
      sns_topic_arn = module.alerts.arn
      events        = ["UpdateTableMetadataLocation"]
      enabled       = false
    }
  }
}

module "returns" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "returns"

  existing_table_bucket = { arn = module.lake.arn }
  kms_key_arn           = module.kms.arn

  namespaces = { support = {} }

  tables = {
    returns = {
      namespace = module.lake.namespaces["sales"]
      schema = [
        { name = "return_id", type = "uuid", required = true },
        { name = "order_id", type = "long", required = true },
      ]
    }
    tickets = {
      namespace = "support"
    }
  }
}

module "reader_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "lake-reports"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    read-tables = { json = module.lake.reader_policy_json }
  }
}

module "writer_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "lake-etl"
  trusted_services = ["glue.amazonaws.com"]

  inline_policies = {
    write-tables = { json = module.lake.writer_policy_json }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the bucket name. Lowercase letters, digits and `-`. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the bucket name. The whole name has at most 63 characters. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `existing_table_bucket` | `{ arn }` of a table bucket that another call owns, in the same account and Region. | `object({...})` | `null` | No |
| `encryption` | `customer_key` or `aws_key`, the default of the bucket. A change applies to new tables only. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Full ARN of your KMS key. Required with `customer_key`. | `string` | `null` | No |
| `force_destroy` | Destroy the bucket with everything in it. Apply `true` before the destroy. | `bool` | `false` | No |
| `unreferenced_file_removal` | `{ enabled = true, unreferenced_days = 3, noncurrent_days = 10 }`. `null` is the same. | `object({...})` | `null` | No |
| `namespaces` | Key to `{ name }`. `name` defaults to the key: lowercase letters, digits and `_`. | `map(object({...}))` | `{}` | No |
| `tables` | Key to `{ namespace, name, schema = [{ name, type, required = false }], properties = {}, encryption, kms_key_arn, compaction = { enabled = true, target_file_size_mb = 512 }, snapshot_management = { enabled = true, min_snapshots_to_keep = 1, max_snapshot_age_hours = 120 }, putrows = false, replicate_to, policy_statements = {}, tags = {} }`. | `map(object({...}))` | `{}` | No |
| `policy_statements` | Sid to `{ principals, actions, conditions = [{ test, variable, values }] }`, on the bucket and all its tables. | `map(object({...}))` | `{}` | No |
| `replication_sources` | Label to `{ role_arn }` of a source in another account. Set on the target. | `map(object({...}))` | `{}` | No |
| `replication` | `{ destinations = { <label> = { table_bucket_arn, kms_key_arn, all_tables = false } }, role = { arn }, managed_policy_arns = [], permissions_boundary_arn }`. | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. See [Alerts](#alerts). | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `arn` | ARN of the table bucket, for `existing_table_bucket` and `replication.destinations`. AWS gives a table bucket no other ID, so there is no `id`. | No |
| `name` | Name of the table bucket, for the Athena catalog `s3tablescatalog/<name>`. | No |
| `namespaces` | Key to namespace name, for `tables[*].namespace` of another call. | No |
| `table_arns` | Key to table ARN, for IAM policies and PutRows producers. | No |
| `reader_policy_json` | Lists and reads the whole bucket. For `inline_policies` of `security/iam/role`. | No |
| `writer_policy_json` | Also writes, and creates namespaces and tables. For `inline_policies` of `security/iam/role`. | No |
| `replication_role_arn` | Role that replicates, for `replication_sources` of the target and key policies. `null` without replication. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. For the policy of the SNS topic. | No |

The two policies cover every table of the bucket, also with `existing_table_bucket`. For a role that may use one table
only, write a statement with its `table_arns` entry.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| A key of `tables` renamed or removed | **Deletes the table and its data.** To rename a key only, add a `moved` block |
| `tables[*].name` or `.namespace` | Renames the table, the data stays. Queries and policies must use the new name |
| `tables[*].encryption` or `.kms_key_arn` set or changed | **Replaces the table: its data is deleted.** Pass the ARN as written or from a resource, not through a data source that Terraform reads late. Removing both does nothing |
| `tables[*].schema`, `.properties` | Nothing: ignored after creation |
| `namespaces[*].name` or a key | Replaces the namespace, which AWS refuses while it has tables. Add a new one, move the tables, apply, then remove the old one |
| `application`, `environment`, `name` | **Replaces the bucket: every table of this call is deleted first.** Tables of others stop it, unless `force_destroy` is applied |
| `existing_table_bucket.arn` | **Replaces the namespaces and tables of this call** |
| Setting or removing `existing_table_bucket` | Destroys or creates the bucket. Move the state with `terraform state mv` first |
| `encryption`, `kms_key_arn` | In place, for new tables only. Keep the old key while a table uses it |
| Maintenance settings, policies, `replication`, alarms, alerts | In place. Removed replication stops, and the replicas stay in the target |

To destroy a target bucket, set `force_destroy = true` and apply first: its replicas are not in Terraform.
`unreferenced_days` shorter than your longest write can break a table, and removed files cannot be restored by you.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Creating a table fails with a KMS error | The key does not allow `maintenance.s3tables.amazonaws.com` | See [Key policy](#key-policy) |
| A table does not show up in Athena | No `s3tablescatalog`, or a name with capital letters | See [Query the tables](#query-the-tables) |
| Old snapshots stay | The table has Iceberg tags, branches or `history.expire` properties | Remove them with your engine |
| Replication status `FAILED` | A permission or key statement is missing, or the target is gone | Read `failureMessage`, fix it, AWS tries again |
| A namespace cannot be deleted | It has tables that an engine made | Drop them first |

AWS [quotas](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-regions-quotas.html): 100 table buckets
for each account and Region, 10,000 namespaces and 100,000 tables for each bucket (all can be raised), and 5
replication destinations. The module does not check the first three.

### Sandbox test

`tests/sandbox` creates a key, a topic, a target bucket and a bucket with tables, policies, replication, an alarm and an
alert. A second call adds a table. Then it changes a schema and checks that the table stays. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It does not cover another account or Region.
- The KMS key stays in "Pending deletion" for 7 days.

## AWS References

- Table buckets and tables: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables.html
- KMS permissions: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-kms-permissions.html
- PutRows: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-putrows-setting-up.html
- Maintenance: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-maintenance.html
- Replication: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-replication-setting-up.html
- Actions and cross-account access: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-setting-up.html
- Metrics: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-metrics-dimensions.html
- Events: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-eventbridge.html
