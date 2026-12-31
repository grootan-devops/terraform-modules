# Amazon OpenSearch Ingestion Module

Collects records, changes them on the way and loads them into OpenSearch, and a copy into S3, without own servers or code.

With only the required inputs you get one pipeline with an address in your VPC, a role with only the rights that your source and sink need, and a bucket for the records that OpenSearch refuses.

**It costs money while it does nothing.** At least one compute unit (`units.min`) runs all day and is paid by the hour. [Stop it](#stop-and-start) when you do not need it.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for each way of records into OpenSearch |
| Price while idle | At least one unit by the hour, all day |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `network.subnet_ids` | `network/vpc` `subnet_ids` | A private tier in two zones |
| `network.security_group_ids` | `network/security-group` `id` | Who may send |
| `source_data.kinesis.stream_arn` | `analytics/kinesis` `arn` | Reads a stream |
| `source_data.kinesis.kms_key_arn` | `security/kms` `arn` | Reads the encrypted stream |
| `source_data.s3.queue.arn` | `integration/sqs` `arn` | New files in a bucket |
| `source_data.dynamodb.table_arn` | `database/dynamodb` `arn` | A live copy of a table |
| `sink.collection.arn` | `analytics/opensearch/serverless` `arn` | Where the records go |
| `sink.collection.endpoint` | `analytics/opensearch/serverless` `endpoint` | The address for it |
| `sink.collection.name` | `analytics/opensearch/serverless` `name` | The name for its access rules |
| `sink.domain.arn` | `analytics/opensearch/domain` `arn` | The same with own servers |
| `sink.domain.endpoint` | `analytics/opensearch/domain` `endpoint` | The address for it |
| `sink.s3.bucket_arn` | `storage/s3/standard` `arn` | A second copy in a bucket |
| `sink.s3.kms_key_arn` | `security/kms` `arn` | Writes to this encrypted bucket |
| `failed_records.bucket_arn` | `storage/s3/standard` `arn` | Records that OpenSearch refused |
| `failed_records.kms_key_arn` | `security/kms` `arn` | Encrypts them |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the records |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `network/vpc-endpoint` `opensearch_endpoints[*].arn` |
| `role_arn` | `analytics/opensearch/serverless` `writer_arns[*]` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `units.min` | `1` | `1` | `1` | `1` |
| `units.max` | `1` | `2` | `4` | `8` |
| `persistent_buffer` | `false` | `false` | `false` | `false` |
| `logs.create` | `true` | `true` | `true` | `true` |
| `logs.retention_in_days` | `3` | `14` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

Only when somebody asks for high availability: `units.min = 2`, and `persistent_buffer` for `http` and `otel`. In dev destroy it when nobody works on it: the unit runs also without records. For small amounts a function that writes to OpenSearch is cheaper.

## Architecture & Managed Resources

```mermaid
flowchart LR
  apps[Apps, OpenTelemetry] -->|ingest_urls| pipe["aws_osis_pipeline.this"]
  sources[S3 with SQS, Kinesis, DynamoDB, Kafka] --> pipe
  role["module.pipeline_role"] --> pipe
  pipe --> col[analytics/opensearch/serverless]
  pipe --> domain[analytics/opensearch/domain]
  pipe --> s3[storage/s3/standard]
  pipe -->|refused| failed[failed_records]
  pipe --> logs[module.logs]
  pipe --> alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_osis_pipeline.this` | Always | `source_data`, `processors`, `sink`, `definition`, `units`, `network`, `persistent_buffer` |
| `module.pipeline_role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | On | `pipeline_role`, `access` |
| `aws_osis_pipeline_endpoint.this["<label>"]` | One per entry | `extra_vpcs` |
| `aws_osis_resource_policy.this[0]` | Off | `allowed_account_ids` |
| `module.logs[0]` ([`observability/cloudwatch/log-group`](../../../observability/cloudwatch/log-group/README.md)) | Off | `logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |
| `terraform_data.region` | Always | Keeps the name of the role |

### This module or Firehose?

| | This module | [`analytics/firehose`](../../firehose/README.md) |
| --- | --- | --- |
| Price without records | Paid by the hour | Nothing |
| Change records | Many [processors](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/pipeline-config-reference.html), such as grok, without code | A Lambda function |
| Reads by itself from | S3, Kinesis, DynamoDB, Kafka | Kinesis, Kafka |
| OpenTelemetry | Yes | No |
| Other targets than OpenSearch and S3 | No | Iceberg, Redshift, Splunk, HTTPS |

### Sources

| `source_data` | Fields | Good to know |
| --- | --- | --- |
| `http` | `path` (`/ingest`) | Apps send a JSON list with `POST`, signed with the service name `osis` |
| `otel` | `signal` (`logs`, `metrics`, `traces`), `path` (`/v1/<signal>`) | One kind for each pipeline |
| `s3` | `queue` (`arn`, `url`), `bucket_arns`, `format` (`json`, `lines`, `csv`), `compression` (`automatic`), `kms_key_arns` of bucket and queue | The bucket tells the queue about new files: `notifications` of `storage/s3/standard` and `producers` of `integration/sqs` |
| `kinesis` | `stream_arn`, `format` (`json`, `lines`), `from_start` (`false`), `fan_out` (`false`), `kms_key_arn` | `fan_out = true` makes an own consumer, which costs more and is faster. It does not work with a stream of another account |
| `dynamodb` | `table_arn`, `kms_key_arn`, `export_bucket` (`arn`, `path`, `kms_key_arn`) | The table needs a stream with new and old images, and point-in-time recovery for the export. Without `export_bucket` only new changes come |
| `msk` | `cluster_arn`, `topic`, `group`, `format` (`json`, `plaintext`) | The cluster needs login with IAM, several-VPC access, and [a policy](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/configure-client-msk.html) for `osis.amazonaws.com` and `osis-pipelines.amazonaws.com` |

For everything else write `definition`, the YAML of Data Prepper, and give the rights in `access`. Passwords belong into a secret, read with `aws_secrets` in the YAML and the right `secretsmanager:GetSecretValue` in `access`.

### Sinks

- **`collection`:** put `role_arn` into `writer_arns` of `analytics/opensearch/serverless`. AWS connects the pipeline to a private collection by itself and writes this into a network policy with the **name of the pipeline**. The module never manages that policy, and you should not give this name to another one.
- **`domain`:** allow `role_arn` in the policy of the domain, and with fine-grained access control also as a backend role. AWS does not take a custom address.
- **`s3`:** alone or as a second copy of every record.
- `index` can use a date, `logs-%{yyyy.MM.dd}`, or a field, `${type}`. In HCL write `%%{` and `$${`.
- With `dynamodb` the documents get the key of the item, and a deleted item goes away in OpenSearch too. A collection of the type `time_series` does not take own IDs.

### Keep every record

- `failed_records` gets what OpenSearch refuses, for example because of a wrong field. Nothing sends it again: correct the cause and load the files.
- `s3`, `kinesis`, `dynamodb` and `msk` read again after a failure. `http` and `otel` hold records in memory: use `persistent_buffer = true` when the sender cannot send twice. It needs `units.min = 2`.

### Stop and start

```bash
aws osis stop-pipeline --pipeline-name <id>
aws osis start-pipeline --pipeline-name <id>
```

A stopped pipeline costs no compute units. **After a start, `s3`, `dynamodb` and other sources that it reads begin again from the beginning.** Terraform does not show the state.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `allowed_account_ids`. The other account calls `network/vpc-endpoint` with `opensearch_endpoints` and this `arn`, and gives its roles `producer_policy_json`. A pipeline with `network.public` needs a role of this account that they assume |
| Read a Kinesis stream of another account | `source_data.kinesis.stream_arn`. The policy of the stream, and of its key, must allow `role_arn`. With `fan_out` AWS also needs a `consumer_arn`: write a `definition` for it |
| Create it in another Region | `providers = { aws = aws.<alias> }`. With a VPC the sink must be in the same Region |
| Copy it to other Regions | Not supported by AWS. Make one call for each Region |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-26.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| "Attach to VPC", which DocumentDB, own OpenSearch and Kafka servers in a VPC need as a source | Console or AWS CLI | For DocumentDB use [`compute/lambda`](../../../compute/lambda/README.md) with its change stream |
| Stop and start | [AWS CLI](#stop-and-start) | - |

### Not covered

| Left out | Reason |
| --- | --- |
| VPC endpoints that you manage yourself (`CUSTOMER`) | They must be made again after each stop |
| `sts_role_arn` in the YAML | The module gives the role to the pipeline itself |

### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `application`, `environment`, `name`, `pipeline_name`, `network` | A new pipeline with a new address. Records in memory or in the persistent buffer are lost: stop the senders first |
| From a private to a public collection or domain, or back to another private one | AWS may refuse it. Make another pipeline |
| `source_data`, `processors`, `sink`, `definition`, `units`, `persistent_buffer`, `logs` | Changed in place, in some minutes |

## Security & Compliance Guardrails

- The role has only the rights of the source and sink that you name.
- `aoss:CreateSecurityPolicy`, `GetSecurityPolicy`, `UpdateSecurityPolicy` and `BatchGetCollection` take only `*` as the resource. A condition limits them to your collection. With `sink.collection.public = true` only the last one stays.
- AWS documents `kafka-cluster:*Topic*` and `AlterCluster` for Kafka. The module leaves out what only writing needs.
- The trust of the role has no limit to the account, because the AWS page about it shows none.
- Every request to the pipeline needs a signature and `osis:Ingest`.
- `definition` is in the Terraform state and in the console: never write a password into it.

### Key policy

With `logs.create = true` the key must allow CloudWatch Logs, as in the complete example. The persistent buffer uses the key through the role.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. A destroy loses records in the buffer; data in OpenSearch and S3 stays. |
| Backup | Nothing to back up: the code is the copy. |
| Encryption | Your key for the persistent buffer and the logs. `encryption = "aws_key"` uses a key of AWS. |
| Encryption in transit | Always HTTPS. |
| Logging | Off. `logs = { create = true }` keeps errors and warnings for 3 days. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | The role of the module, with your boundary and policies in `pipeline_role`, or your own role. |
| Public access | Off. Only `network.public = true` gives an address on the internet, still with a signature. |
| High availability | Two or more `units.min` run in two or three zones. **The default of 1 runs in one.** |
| Secrets | None. |
| Cost | Compute units by the hour, also without records: [prices](https://aws.amazon.com/opensearch-service/pricing/). `units.max` is your limit. |

### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `max_units` | At `units.max` for 45 minutes | Raise it |
| `refused_documents`, `failed_records` | 1 | Look at the files in `failed_records` |
| `buffer_full` | 80 percent for 45 minutes | Raise `units.max`, or look if OpenSearch is slow |
| `failed_files`, with `s3` | 1 | Look at the file and the rights |
| `refused_senders`, with `http` and `otel` | 1 | Give the sender `producer_policy_json` |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-26: OpenSearch Ingestion is on none of the AWS lists of ending services. In provider 6.75.0 only the attribute `id` of `aws_osis_pipeline` is deprecated, and the module does not use it. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Events of apps and a stream of orders go to a private collection, and documents go to S3 with an own definition.

These cannot be combined: `definition` with `source_data`, `sink`, `processors` or `failed_records`; `sink.collection` and `sink.domain`; `network.public` with a VPC, `extra_vpcs` or `allowed_account_ids`; `access` and an own role.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change makes a new pipeline. | `string` | `**Required**` | Yes |
| `environment` | Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change makes a new pipeline. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `pipeline_name` | Own name of the pipeline, 3 to 28 lowercase letters, digits and -. Null (default) is `<application>-<environment>-<name>`. It is part of the address. A change makes a new pipeline. | `string` | `null` | No |
| `encryption` | Encryption of the persistent buffer and the logs: customer_key (default) uses kms_key_arn, aws_key uses a key of AWS. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key for the persistent buffer and the logs, in the same account and Region. Needed with encryption customer_key. Create it with security/kms. | `string` | `null` | With `customer_key` |
| `source_data` | Where records come from, exactly one. http (path) and otel (signal logs, metrics or traces, path) receive what your apps send. s3 reads new files that a queue names. kinesis reads a stream. dynamodb reads the changes of a table, and with export_bucket first the whole table. msk reads a topic of Kafka. The README lists the fields. For other sources use definition. | `object({...})` | `null` | No |
| `processors` | Steps that change the records, as a JSON list from jsonencode([...]), such as [{ grok = { match = { message = ["%{COMMONAPACHELOG}"] } } }]. The names are those of Data Prepper. Empty (default) changes nothing. Not with definition. | `string` | `"[]"` | No |
| `sink` | Where records go: collection (OpenSearch Serverless: arn, endpoint and name from analytics/opensearch/serverless, index, public = true for a public collection) or domain (arn and endpoint, index), and s3 (bucket_arn, path, format ndjson or json, compression, seconds, kms_key_arn), alone or as a second copy. index may use fields and dates, such as logs-%{yyyy.MM.dd}. document_id takes the ID from a field. | `object({...})` | `null` | No |
| `failed_records` | Bucket for records that OpenSearch refuses, such as wrong fields: arn, path (failed/) and kms_key_arn of the bucket. Needed with sink.collection and sink.domain, or these records are lost. Not with definition: write dlq there. | `object({...})` | `null` | No |
| `definition` | Own pipeline in YAML of Data Prepper, in place of source_data, processors, sink and failed_records, for more sources, several steps or routes. Give its rights in access. Do not write a password in it: use an entry aws_secrets. | `string` | `null` | No |
| `access` | More rights for the role of the module, by a label (letters and digits): actions, resources and conditions. Needed for what definition or a processor uses. | `map(object({...}))` | `{}` | No |
| `units` | Compute units (OCU): min (1) always runs and is **paid by the hour, also without a record**; max (4) is the limit under load. Two or more min work in two zones, which AWS recommends for http and otel. persistent_buffer needs min 2. | `object({...})` | `{}` | No |
| `persistent_buffer` | Keep records of http and otel on disk in several zones until they are written, so that they survive a failure. It uses half of the units. false (default) keeps them in memory. Pull sources need none: they read again. | `bool` | `false` | No |
| `network` | Where http, otel and definition receive records: subnet_ids (1 to 3, better 2) and security_group_ids that allow port 443 from the senders. public = true (default false) gives an address on the internet instead; requests still need a signature. Not needed for sources that the pipeline reads. A change makes a new pipeline. | `object({...})` | `{}` | No |
| `extra_vpcs` | More VPCs of this account whose apps send to the pipeline, by a label: subnet_ids and security_group_ids that allow port 443. Only with network.subnet_ids and units.min of 2. | `map(object({...}))` | `{}` | No |
| `allowed_account_ids` | Other accounts that may connect a VPC of theirs to the pipeline, with `opensearch_endpoints` of `network/vpc-endpoint` there. Their roles also need producer_policy_json. Only with network.subnet_ids and units.min of 2. | `set(string)` | `[]` | No |
| `pipeline_role` | Role with which the pipeline reads and writes. The module creates one with only the rights that the inputs need. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the created role. | `object({...})` | `{}` | No |
| `logs` | Log with errors and warnings of the pipeline, off by default: set create = true. It keeps retention_in_days (3) and uses the encryption of the module. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys: max_units (units at the max for 45 minutes), failed_records and refused_documents (1, with an OpenSearch sink), buffer_full (80 percent for 45 minutes), failed_files (1, with s3) and refused_senders (1, with http and otel). With definition only max_units. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the pipeline, for the AWS CLI commands that stop and start it. | No |
| `arn` | ARN of the pipeline, for `opensearch_endpoints` of `network/vpc-endpoint` in another account and for policies. | No |
| `ingest_urls` | Addresses with their path, https://..., to which apps send records with http and otel. With definition without a path. Empty for sources that the pipeline reads. | No |
| `role_arn` | ARN of the role of the pipeline, for writer_arns of analytics/opensearch/serverless, the policy of a domain or a cluster, and key policies. It is known before the pipeline is ready. | No |
| `producer_policy_json` | IAM policy for a role that sends records to the pipeline. Attach it with inline_policies of security/iam/role. Null for sources that the pipeline reads. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| `Create failed` right after the first apply | The role needs some seconds in IAM, or the definition is wrong | Apply again, then look at the reason in the console |
| No records in a collection | `role_arn` is not in `writer_arns` | Add it. The pipeline tries again |
| Records come twice | A source is read again after a failure | `document_id` |
| Error 403 for a sender | No signature, or the wrong service name | Sign for `osis`, and give `producer_policy_json` |

[Quotas](https://docs.aws.amazon.com/general/latest/gr/opensearch-service.html): 50 pipelines, 24,000 characters for a definition (the plan checks it), 1 OpenSearch for a pipeline.

### Sandbox test

`tests/sandbox` makes a key, a bucket and a pipeline from HTTP to S3 with a persistent buffer, then makes it smaller. How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var` for `sandbox_region` and `sandbox_account_id`.
- The key stays in "Pending deletion" for 7 days.
- It sends no record, and tests no OpenSearch, no VPC and no source that the pipeline reads.

## AWS References

- What it can do: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/osis-features-overview.html>
- Processors and limits of the YAML: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/pipeline-config-reference.html>
- Compute units: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/ingestion-scaling.html>
- Collections: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/pipeline-collection-access.html>
- Domains: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/pipeline-domain-access.html>
- VPC: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/pipeline-security.html>
- Other accounts: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/cross-account-pipelines.html>
- Metrics: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/monitoring-pipeline-metrics.html>
