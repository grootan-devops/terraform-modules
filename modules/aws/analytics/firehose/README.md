# Amazon Data Firehose Module

One stream that collects records and delivers them by itself: to S3, Iceberg tables, Redshift, OpenSearch, Splunk or an HTTPS address. There are no servers and no code to run.

With only the required inputs you get an encrypted stream that apps send to. It writes compressed files into your bucket every 5 minutes or 64 MB, with a role that may only write there.

### Architecture & Managed Resources

```mermaid
flowchart LR
  apps[Apps, SNS, SES, WAF, EventBridge, logs] -->|arn, producer_policy_json| stream["aws_kinesis_firehose_delivery_stream.this"]
  source[Kinesis or MSK] -->|stream_source| stream
  key[security/kms] -->|kms_key_arn| stream
  role["module.delivery_role"] -->|role_arn| stream
  fn[compute/lambda] -->|processing.lambda| stream
  stream -->|destination| target[S3, Iceberg, Redshift, OpenSearch, Splunk, HTTPS]
  stream -->|failed records| bucket[bucket]
  stream --> logs["module.error_logs"]
  stream --> alarms["module.alarms"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_kinesis_firehose_delivery_stream.this` | Always | The inputs below |
| `module.delivery_role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | On | `delivery_role` |
| `module.error_logs[0]` ([`log-group`](../../observability/cloudwatch/log-group/README.md)) | Off | `error_logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |
| `terraform_data.region` | Always | Keeps the name of the role |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Raw files in S3, for landing | Nothing: this is the default |
| JSON files that Athena can read | `processing = { add_newline = true }`. Without it all records are on one line |
| Tables for bronze, without own code | `destination = { iceberg = {...} }` |
| Parquet files with the columns of a Glue table | `destination.s3.format` |
| A folder for each customer or country | `destination.s3.partition_by` |
| Many readers of the same live data | `analytics/kinesis`, with this stream as one reader (`stream_source.kinesis`) |
| Change or drop records on the way | `processing.lambda` |
| Logs of a CloudWatch Logs subscription | `processing = { unzip_logs = true }`, or `destination = { s3 = { compression = "UNCOMPRESSED" } }`, because they arrive zipped |
| Logs of WAF | `stream_name = "aws-waf-logs-..."` |
| Logs of a REST API | `stream_name = "amazon-apigateway-..."` |
| Logs that AWS services deliver themselves | `tags = { LogDeliveryEnabled = "true" }` |
| One file, such as a scraped page | Not this module: write it straight to `storage/s3/standard` |

**`bucket` is always needed.** It is the target for `s3`, the place in between for `redshift`, and the place for failed records for all others.

#### Destinations

| Kind | Fields | Good to know |
| --- | --- | --- |
| `s3` | `path`, `time_zone`, `compression` (`GZIP`), `file_extension`, `partition_by`, `partition_retry_seconds`, `lambda_partitions`, `format` | Without a date in `path`, AWS adds `yyyy/MM/dd/HH/` |
| `iceberg` | `tables`, `table_bucket_arn` or `data_bucket`, `route`, `append_only`, `kms_key_arn`, `lake_formation` | See [Iceberg tables](#iceberg-tables) |
| `redshift` | `jdbc_url`, `secret`, `table`, `columns`, `copy_options` | **Redshift must have a public address and let the [addresses of Firehose](https://docs.aws.amazon.com/firehose/latest/dev/controlling-access.html#using-iam-rs-vpc) in**, without enhanced VPC routing. For a private one load the files from S3 instead |
| `opensearch` | `domain_arn`, `index`, `rotate_index` (`day`), `document_ids` (`firehose`), `vpc` | Map the role in OpenSearch, see [After the first apply](#after-the-first-apply) |
| `opensearch_serverless` | `endpoint`, `collection_arn`, `index`, `vpc` | The role needs a data access policy of the collection |
| `splunk` | `url`, `secret`, `type` (`raw`), `wait_seconds` (180) | Set `only_message = true` for logs |
| `https` | `url`, `name`, `secret`, `gzip` (`true`), `attributes` | Datadog, New Relic, Dynatrace, Elastic and others give you the address. Not for an address in a VPC |

**Secrets:** only `secret = { arn, kms_key_arn }`, a secret of `security/secrets-manager`. Its JSON is `{"username", "password"}` for Redshift, `{"hec_token"}` for Splunk and `{"api_key"}` for HTTPS.

#### Iceberg tables

| Tables in | Set |
| --- | --- |
| S3 Tables (`storage/s3/table`) | `table_bucket_arn`, and `kms_key_arn` when the tables use your key. `database` is the namespace. It needs `s3_tables_catalog` in [`account-settings/s3`](../../account-settings/s3/README.md#s3-tables-catalog) |
| S3 Tables with Lake Formation | The same with `lake_formation = true`, and a grant for `role_arn` in `analytics/lake-formation` |
| A normal bucket (`tables` of `analytics/glue`) | `data_bucket = { arn, prefix }`, where the files of the tables are. `bucket` by default |

- **One table:** every record goes there. **Several tables:** `route` names the table of each record, or your function does.
- `route` has [jq](https://jqlang.github.io/jq/manual/v1.6/) expressions: `table = ".kind"` takes a field, and a fixed text needs quotes inside: `database = "\"bronze\""`.
- **Only new rows by default** (`append_only = true`), and AWS then raises the speed by itself. To change or delete rows set `append_only = false`, `unique_keys` and `route.operation`. A change of `append_only` makes a new stream.
- The table must exist, in format version 2, with the names and types of the JSON fields. Unknown fields are dropped, and wrong types go to the errors. Send one JSON object in each record.
- Use only one stream for a table. Not in China, GovCloud and a few [other Regions](https://docs.aws.amazon.com/firehose/latest/dev/apache-iceberg-considerations.html).
- S3 Tables compact small files by themselves. For normal buckets use `optimize` of `analytics/glue`.

#### Speed and cost

| Destination | `buffer` by default | Allowed |
| --- | --- | --- |
| `s3`, `iceberg`, `redshift` | 300 s, 64 MB | 0 to 900 s, 1 to 128 MB |
| `opensearch`, `opensearch_serverless` | 60 s, 5 MB | 0 to 900 s, 1 to 100 MB |
| `https` | 60 s, 5 MB | 0 to 900 s, 1 to 64 MB |
| `splunk` | 60 s, 5 MB | 0 to 60 s, 1 to 5 MB |

- `partition_by` and `format` need 64 MB or more, and `partition_by` 60 s or more.
- **AWS counts each record of an app as at least 5 KB.** Many tiny records cost much more than their size: put several into one record where the destination allows it.
- No fixed price, except the network interfaces of `vpc`, which cost money per hour and zone.

#### After the first apply

- **OpenSearch domain with fine-grained access:** map `role_arn` to a role of OpenSearch that may write the index. Until then `opensearch_refused` fires.
- **OpenSearch Serverless:** add `role_arn` to the data access policy of the collection.
- **Private MSK cluster:** turn on multi-VPC connectivity with IAM, and let `firehose.amazonaws.com` call `kafka:CreateVpcConnection` in the policy of the cluster.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | A stream has no policy of its own. Senders take a role of this account. For a bucket of another account set `bucket.other_account = true`, and let `role_arn` in there |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS. Copy the bucket with `replication` of `storage/s3/standard` |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-26.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Tables and columns that Firehose makes by itself | AWS CLI | A preview of AWS. Make the tables in code |
| A fixed higher speed for direct senders | [Service Quotas](https://docs.aws.amazon.com/firehose/latest/dev/limits.html) | AWS raises it by itself when it is needed |

#### Not covered

| Left out | Reason |
| --- | --- |
| Snowflake | AWS closes it for new customers on 2027-01-14 and ends it on 2027-12-15 |
| Elasticsearch | The old name. Use `opensearch` |
| A database as the source | The preview of AWS ended |
| User names, passwords and keys as inputs | They would be in the state |
| Iceberg tables of another account | Use a stream there |

#### Lifecycle and recreation

**A new stream has a new, empty buffer. Records that wait in the old one can be lost**, so stop the senders and wait for the buffer first.

| Change | Result |
| --- | --- |
| `application`, `environment`, `name`, `stream_name`, `stream_source`, another kind of `destination` | A new stream |
| Turning `partition_by` or `lambda_partitions` on or off, `append_only`, `vpc`, another role for OpenSearch | A new stream |
| Everything else | In place, within some minutes |

### Security & Compliance Guardrails

- The role may use only what the inputs name: this bucket, table, function, secret or index.
- `*` as the resource is only in `ec2:Describe...` with `vpc`, and in `lakeformation:GetDataAccess`. AWS has no smaller choice there.
- The role trusts `firehose.amazonaws.com`, as AWS documents it. AWS names no condition for the account.
- Logins come only from Secrets Manager.
- Network interfaces of `vpc` use your security groups. They must allow port 443 to OpenSearch.

#### Key policy

- **Senders** need `kms:GenerateDataKey` and `kms:Decrypt`: `producer_policy_json` has both. AWS services that send, such as SNS, need them in the key policy or in their role.
- With `error_logs` the key must allow `logs.<region>.amazonaws.com`, as in the complete example.
- **With `customer_key` files are written with `kms_key_arn`, also into a bucket with another key by default.** Set `bucket.kms_key_arn` to the key of the bucket when they differ.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. A destroy loses only records that still wait. Files and tables stay. |
| Backup | Failed records always go to `bucket.error_path`. `keep_original` also keeps every record as it came in. Records wait at most 24 hours. |
| Encryption | Your key by default. `encryption = "aws_key"` uses the key of AWS and the default of the bucket. |
| Encryption in transit | Always. `https` and `splunk` accept only `https://`. |
| Logging | Off. `error_logs` writes why a delivery failed, for 3 days. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | The role of the module, with your boundary and policies in `delivery_role`, or your own role. |
| Public access | None: every sender needs IAM rights. |
| High availability | Managed by AWS over several zones. For `vpc` give a subnet in more than one zone. |
| Secrets | Only the ARN. |
| Cost | By GB, with at least 5 KB for each record, more for `format`, `partition_by`, `unzip_logs` and `vpc`: [prices](https://aws.amazon.com/firehose/pricing/). Give the bucket `retention`. |

#### Alarms

| Alarm | Exists for | Fires at |
| --- | --- | --- |
| `delivery_late` | All | The oldest record waits 900 s, or 600 s more than `buffer`, for 15 minutes |
| `delivery_failed` | All but `iceberg` | A delivery failed in 5 minutes |
| `throttled` | Direct senders | 1 refused record |
| `key_problem` | Direct senders with `customer_key` | 1 error of the key |
| `source_late` | Kinesis | 15 minutes behind |
| `lambda_failed` | `processing.lambda` | A call failed |
| `conversion_failed` | `format` | 1 record |
| `too_many_partitions` | `partition_by`, `lambda_partitions` | Over the quota of folders at once, 500 by default |
| `opensearch_refused` | OpenSearch | The role is refused |

AWS documents no metric for failed deliveries to `iceberg`. Look for files below `error_path`.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-26: on the AWS lists of ending services is only Snowflake, which is not here, and no used argument is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "events"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  bucket      = { arn = "arn:aws:s3:::shop-dev-events" }
}
```

### Complete Production Example

Three streams: app events into two bronze tables of S3 Tables, orders from Kinesis as Parquet with a folder for each country, and WAF logs to Datadog.

These cannot be combined: two kinds of `destination`; `kinesis` and `msk`; `msk` and anything but `s3` and `iceberg`; `table_bucket_arn` and `data_bucket`; `append_only` and `unique_keys`; `format` and `add_newline`; `keep_original` and `iceberg`; `delivery_role.role` and its other fields.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/kinesisfirehose/shop-prod-events"] }]
    }

    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake/*"] }]
    }

    alarms = {
      principals = { Service = ["cloudwatch.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "failed" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events-failed"
  kms_key_arn = module.kms.arn
  retention   = { delete_after_days = 90 }
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn
  namespaces  = { bronze = {} }

  tables = {
    events = {
      namespace = "bronze"
      schema = [
        { name = "id", type = "string", required = true },
        { name = "kind", type = "string" },
        { name = "happened_at", type = "timestamp" },
      ]
    }
    clicks = {
      namespace = "bronze"
      schema    = [{ name = "id", type = "string", required = true }, { name = "page", type = "string" }]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"
  tags        = { Team = "data" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  bucket = {
    arn         = module.failed.arn
    kms_key_arn = module.kms.arn
    error_path  = "events/!{firehose:error-output-type}/!{timestamp:yyyy/MM/dd}/"
  }

  destination = {
    iceberg = {
      table_bucket_arn = module.lake.arn
      kms_key_arn      = module.kms.arn
      append_only      = true
      tables = {
        events = { database = "bronze", table = "events" }
        clicks = { database = "bronze", table = "clicks" }
      }
      route = { database = "\"bronze\"", table = "if .kind == \"click\" then \"clicks\" else \"events\" end" }
    }
  }

  buffer        = { seconds = 60, megabytes = 64 }
  retry_seconds = 600

  processing = {
    lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-clean-events:live", megabytes = 2, seconds = 30, retries = 2 }
  }

  error_logs = { create = true, retention_in_days = 7 }

  delivery_role = {
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["throttled"]
    thresholds    = { delivery_late = 1200 }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "app"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    send-events = { json = module.events.producer_policy_json }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
  bucket      = { arn = module.failed.arn }

  stream_source = {
    kinesis = {
      stream_arn  = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-prod-orders"
      kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
    }
  }

  destination = {
    s3 = {
      path         = "orders/country=!{partitionKeyFromQuery:country}/day=!{timestamp:yyyy-MM-dd}/"
      time_zone    = "Europe/Berlin"
      partition_by = { country = ".country" }
      format       = { type = "parquet", database = "shop", table = "orders" }
    }
  }

  processing    = { split_json = true }
  keep_original = { path = "orders-original/" }
}

module "waf_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "waf-logs"
  stream_name = "aws-waf-logs-shop-prod"
  encryption  = "aws_key"
  bucket      = { arn = module.failed.arn, kms_key_arn = module.kms.arn }

  destination = {
    https = {
      url        = "https://aws-kinesis-http-intake.logs.datadoghq.eu/v1/input"
      name       = "Datadog"
      secret     = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/datadog-AbCdEf", kms_key_arn = module.kms.arn }
      attributes = { env = "prod" }
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new stream, and records that wait in the old one can be lost. | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new stream. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. For logs that AWS services deliver themselves add LogDeliveryEnabled = "true". At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `stream_name` | Own full name of the stream, for services that accept only a fixed start: aws-waf-logs-... for WAF, amazon-apigateway-... for API Gateway. Null (default) is <application>-<environment>-<name>. A change makes a new stream. | `string` | `null` | No |
| `encryption` | Encryption of records that wait in the stream, of the files it writes and of its log: customer_key uses kms_key_arn, aws_key uses the key of AWS and the default of each bucket. A stream that reads from Kinesis or Kafka stores no records itself. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key, in the same Region. Needed with encryption customer_key. Create it with security/kms. | `string` | `null` | With `customer_key` |
| `stream_source` | Where records come from. Empty (default): apps and AWS services send them. kinesis reads a Kinesis stream: stream_arn, and kms_key_arn when it has your key. msk reads a Kafka topic, only for s3 and iceberg: cluster_arn, topic, public = true for public brokers, and start_at, a time such as 1970-01-01T00:00:00Z for everything (now by default). A change makes a new stream. | `object({...})` | `{}` | No |
| `bucket` | S3 bucket that every stream needs: the files for the destination s3, the files in between for redshift, and failed records for all others. arn, kms_key_arn (kms_key_arn of the module, or the default of the bucket with aws_key), error_path for failed records, and other_account = true for a bucket of another account. | `object({...})` | `**Required**` | Yes |
| `destination` | Where records go, exactly one. Empty (default) is s3 with its defaults. s3: files, also as Parquet or ORC and in folders by a field. iceberg: tables in S3 Tables or Glue. redshift, opensearch, opensearch_serverless, splunk and https. Logins are only the ARN of a secret. The README lists the fields of each. Another kind of destination makes a new stream. | `object({...})` | `{}` | No |
| `buffer` | How long records are collected before delivery: after seconds or at megabytes, whichever comes first. More makes fewer and bigger files, less is faster. Null takes the default of the destination: 300 s and 64 MB for s3, iceberg and redshift, 60 s and 5 MB for the others. | `object({...})` | `{}` | No |
| `retry_seconds` | How long AWS tries again when the destination refuses records, 0 to 7200, before they go to error_path. Null takes 300, and 3600 for redshift. Not for s3, which AWS tries for 24 hours. | `number` | `null` | No |
| `processing` | Changes on the way, in this order. unzip_logs = true opens records of a CloudWatch Logs subscription, and only_message keeps only the text of each log line. split_json splits several JSON objects in one record, with partition_by. lambda is your function: arn with a version or alias, megabytes (1, and 0.25 for splunk), seconds (60) and retries (3). add_newline puts each record on its own line, which Athena needs for JSON. | `object({...})` | `{}` | No |
| `keep_original` | Also keep every record as it came in, at path (original/) of bucket. Null (default) is off; failed records are always kept. another_bucket = { arn, kms_key_arn } takes another bucket, only for s3 and redshift. Not for iceberg, which AWS does not support. | `object({...})` | `null` | No |
| `error_logs` | Log of failed deliveries, off by default: set create = true. It keeps retention_in_days (3) and uses the encryption of the module. | `object({...})` | `{}` | No |
| `delivery_role` | Role with which Firehose reads and writes. The module creates one with only the rights that the inputs need. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the created role. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys: delivery_late (900 seconds, or 600 more than the buffer), delivery_failed, throttled, key_problem, source_late, lambda_failed, conversion_failed, too_many_partitions, opensearch_refused. Only those that fit your source and destination exist. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the stream. AWS uses the ARN for it. | No |
| `arn` | ARN of the stream, for the services that send to it: integration/sns, integration/ses/sending, integration/eventbridge/pipe and rules, integration/api-gateway/rest, network/waf, network/vpc and observability/cloudwatch. | No |
| `name` | Name of the stream, for an app that calls PutRecord. | No |
| `role_arn` | ARN of the role that delivers. A bucket, key, domain or Lake Formation grant that names roles must allow it. | No |
| `producer_policy_json` | IAM policy for a role that sends records. Attach it with inline_policies of security/iam/role. Null when the stream reads from Kinesis or Kafka. | No |
| `log_group_name` | Name of the log group with failed deliveries, for example to leave it out of an account-wide subscription. Null while error_logs is off. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| The apply waits for minutes | IAM needs some time, and the provider tries again | Wait |
| Athena reads only the first record of a file | The records have no line breaks | `processing.add_newline` |
| Zipped files that contain zipped logs | CloudWatch Logs sends them zipped | `processing.unzip_logs`, or `compression = "UNCOMPRESSED"` |
| `AccessDenied` for SNS or another service that sends | The key does not allow it | [Key policy](#key-policy) |
| Nothing in the Iceberg table, files below `errors/` | Names, types or the format version do not fit, or Lake Formation refuses | Open a file below `errors/`: it has the reason |
| Status 413 of an HTTPS address | The requests are too big | Lower `buffer.megabytes` |

[Quotas](https://docs.aws.amazon.com/firehose/latest/dev/limits.html): 1,000 KB for each record, 1 or 5 MB a second for direct senders by Region at the start, and 500 folders at once.

### Sandbox test

`tests/sandbox` makes a key, a bucket and a table bucket, then a stream with folders by a field, one to S3 Tables and one to an HTTPS address. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- `s3_tables_catalog` of `account-settings/s3` must be on in the Region, in IAM mode.
- The key stays in "Pending deletion" for 7 days.
- It sends no records.

## AWS References

- Rights of the role: https://docs.aws.amazon.com/firehose/latest/dev/controlling-access.html
- Folders and dates in S3: https://docs.aws.amazon.com/firehose/latest/dev/s3-prefixes.html
- Folders by a field: https://docs.aws.amazon.com/firehose/latest/dev/dynamic-partitioning.html
- Iceberg tables: https://docs.aws.amazon.com/firehose/latest/dev/apache-iceberg-destination.html
- S3 Tables: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-integrating-firehose.html
- Secrets: https://docs.aws.amazon.com/firehose/latest/dev/secrets-manager-whats-secret.html
- Metrics: https://docs.aws.amazon.com/firehose/latest/dev/monitoring-with-cloudwatch-metrics.html
