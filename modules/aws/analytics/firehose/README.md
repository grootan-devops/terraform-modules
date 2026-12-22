# AWS Kinesis Data Firehose Module

Creates one Amazon Data Firehose stream (`aws_kinesis_firehose_delivery_stream`) that delivers to
exactly one destination (Amazon S3, Amazon Redshift, Amazon OpenSearch Service, OpenSearch
Serverless, an HTTPS endpoint or Splunk), together with its own delivery role, its error log group
and optional CloudWatch alarms. Records arrive by Direct PUT or from a Kinesis data stream. The
stream, every S3 object it writes and its log group are encrypted with the caller's customer
managed KMS key.

### Architecture & Managed Resources

```text
 producers (PutRecord)          Kinesis data stream (by ARN)
          \                         /
           v                       v
      +-------------------------------------+      Lambda transform (qualified ARN, optional)
      |  aws_kinesis_firehose_delivery_stream| ---> Glue table (format conversion, optional)
      |  SSE: CUSTOMER_MANAGED_CMK (Direct PUT)
      +-------------------------------------+
           |  assumes                 | errors
           v                          v
   delivery role (security/iam/role)  /aws/kinesisfirehose/<stream> (observability/cloudwatch/log-group)
           |                          streams DestinationDelivery, BackupDelivery
           v
   one destination: S3 | Redshift (+ S3 staging) | OpenSearch | OpenSearch Serverless | HTTPS | Splunk
                    every non-S3 destination also writes failed (or all) records to its S3 target
```

Owned (created and destroyed with the module):

| Resource | Created by | When |
| --- | --- | --- |
| `aws_kinesis_firehose_delivery_stream` | `firehose.tf` | Always |
| Delivery role and its inline policy `delivery` | `security/iam/role` child (`iam.tf`) | Always, one role per stream, never shared |
| Error log group `/aws/kinesisfirehose/<stream name>` and log streams `DestinationDelivery`, `BackupDelivery` | `observability/cloudwatch/log-group` child (`log_group.tf`) | Always (error logging has no switch) |
| CloudWatch metric alarms | `observability/cloudwatch/alarm` child (`alarms.tf`) | `alarms.create = true` (off by default) |

Referenced (passed in as ARNs or IDs, never created): the KMS key, S3 buckets, Redshift cluster,
OpenSearch domain or Serverless collection, HTTPS endpoint, Splunk HEC endpoint, Kinesis source
stream and its key, Lambda transform function, Glue database and table, Secrets Manager secrets and
their keys, subnets and security groups. The module does not create a KMS key, alias, key policy or
grant, any destination, any source, or a VPC endpoint.

The stream name is `<application>-<environment>-<name>` (at most 64 characters, checked at plan).
With `waf_logs_prefix = true` it is `aws-waf-logs-<application>-<environment>-<name>`, which AWS
WAF requires of a logging destination; the `Name` tag keeps the rendered name.

Sources:

- Direct PUT (default, `stream_source = {}`): producers call `PutRecord` and `PutRecordBatch`. The
  stream uses server-side encryption with `kms_key_arn` (`CUSTOMER_MANAGED_CMK`). The module
  exports `producer_policy_json` for producer roles.
- Kinesis data stream (`stream_source.kinesis_stream`): Firehose reads the stream. The provider and
  the API reject Firehose server-side encryption with a Kinesis source, so data at rest is
  protected by the source stream's key and by SSE-KMS on S3. `producer_policy_json` is null.

Switches: `alarms.create` is the only switch. The delivery role and the error log group are always
created; there is no top-level `create`.

High availability: Firehose is a Regional, serverless service with no AZ setting, so the module has
no `ha` object. The failure path is the S3 target that receives failed records (or every record).

Recovery: AWS Backup does not support Firehose streams, so the module creates no backup plan or
vault. Firehose buffers records for at most 24 hours while a destination is unavailable (Direct
PUT; a Kinesis source keeps records for its own retention). The recovery path is the S3 target:
failed records land under `error_output_prefix` (or the backup bucket), and the operator re-drives
them from S3 after the cause is fixed. Test that re-drive in the sandbox on a schedule.

### Security & Compliance Guardrails

Encryption at rest is mandatory. `kms_key_arn` is required and accepts a key ARN only; key IDs
and aliases are rejected at plan. `data.tf` checks the key inline (standard 03 section 3.3):

| Check | Required value |
| --- | --- |
| State | `Enabled` and `enabled = true` |
| Manager | `CUSTOMER` |
| Key spec (allowed list) | `SYMMETRIC_DEFAULT` (Firehose documents symmetric keys only) |
| Key usage | `ENCRYPT_DECRYPT` |
| Account | the caller's account |
| Region | the stack's Region (checked by the `observability/cloudwatch/log-group` child's key check, which reads the same `kms_key_arn`) |

The key encrypts the stream (Direct PUT), every S3 block (`kms_key_arn` is set on the destination,
staging and backup S3 blocks), and the error log group. The module never creates or changes a key,
key policy, alias or grant. Multi-Region key ARNs (`mrk-`) pass the pattern, but Firehose does not
document them; use a single-Region key in the stream's Region.

Key policy statements the caller adds when it creates the key with `security/kms`:

| # | Principal | Actions | Conditions |
| --- | --- | --- | --- |
| K1 | Direct PUT producer roles (`key_user_arns`) | `kms:GenerateDataKey`, `kms:Decrypt` | none required; the module's `producer_policy_json` limits use to `kms:ViaService = firehose.<region>.amazonaws.com` |
| K2 | Terraform apply role | `kms:CreateGrant`, `kms:DescribeKey` | Firehose creates a grant when encryption starts; `kms:GrantIsForAWSResource = true` is expected but not confirmed |
| K3 | Delivery role `role_arn` (optional) | `kms:Decrypt`, `kms:GenerateDataKey` | Optional: the account-root statement delegates to IAM, and the role's inline policy already allows S3 use. Naming the role in the key policy in the same apply risks the IAM consistency race (see Known caveats) |
| K4 | `logs.<region>.amazonaws.com` | `kms:Encrypt*`, `kms:Decrypt*`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:Describe*` | `ArnEquals kms:EncryptionContext:aws:logs:arn = arn:<partition>:logs:<region>:<account>:log-group:/aws/kinesisfirehose/<stream name>` |
| K5 | Delivery role, on the secret's key | `kms:Decrypt` | when the secret uses a customer managed key; `secret_kms_key_arn` defaults to `kms_key_arn` |
| K6 | Delivery role, on the Kinesis source stream's key | `kms:Decrypt` | when `stream_source.kinesis_stream` is set |

Delivery role trust: `firehose.amazonaws.com` with `sts:AssumeRole` and no `Condition`. This
matches the trust policy example under "Allow Firehose to assume an IAM role" on
<https://docs.aws.amazon.com/firehose/latest/dev/controlling-access.html> (read 2026-12-18), which
has no `sts:ExternalId`, `aws:SourceAccount` or `aws:SourceArn` condition. Older versions of that
page added `sts:ExternalId` = the account ID; the current example does not, although the text above
it still says to replace `account-id`. The `security/iam/role` child supports `aws:SourceAccount` and
`aws:SourceArn` trust conditions, not `sts:ExternalId`; whether Firehose sends the source keys is
recorded for the sandbox. Inline statements, each present only when its feature is set:

| Sid | Actions | Resource | Present when |
| --- | --- | --- | --- |
| `S3Bucket` | `s3:GetBucketLocation`, `s3:ListBucket`, `s3:ListBucketMultipartUploads` | each bucket ARN | always |
| `S3Object` | `s3:AbortMultipartUpload`, `s3:GetObject`, `s3:PutObject` | `<bucket>/*` (**wildcard**: the prefix can be an expression evaluated at delivery) | always |
| `S3ObjectAcl` | `s3:PutObjectAcl` | `<bucket>/*` of cross-account buckets (**wildcard**, same reason) | an S3 target sets `cross_account = true` |
| `S3Kms` | `kms:Decrypt`, `kms:GenerateDataKey` | `kms_key_arn` | always; `kms:ViaService = s3.<region>.amazonaws.com` and `kms:EncryptionContext:aws:s3:arn` like the bucket ARN or `<bucket>/*` (the bucket ARN covers S3 Bucket Keys) |
| `Logs` | `logs:PutLogEvents` | the two log stream ARNs | always; the log-group child creates both streams before the stream, so the role needs no `logs:CreateLogStream` |
| `KinesisSource` | `kinesis:DescribeStream`, `kinesis:GetRecords`, `kinesis:GetShardIterator`, `kinesis:ListShards` | source stream ARN | Kinesis source |
| `KinesisSourceKms` | `kms:Decrypt` | source stream key | Kinesis source; `kms:ViaService = kinesis.<region>.amazonaws.com`, encryption context `aws:kinesis:arn` = the stream |
| `Lambda` | `lambda:GetFunctionConfiguration`, `lambda:InvokeFunction` | the qualified function ARN | `processing.lambda` |
| `Glue` | `glue:GetTable`, `glue:GetTableVersion`, `glue:GetTableVersions` | catalog, database and table ARNs | `format_conversion` |
| `Secret` | `secretsmanager:GetSecretValue` | the secret ARN | a destination sets `secret_arn` |
| `SecretKms` | `kms:Decrypt` | `secret_kms_key_arn`, else `kms_key_arn` | a destination sets `secret_arn`; `kms:ViaService = secretsmanager.<region>.amazonaws.com` |
| `OpenSearch` | `es:DescribeDomain`, `es:DescribeDomainConfig`, `es:DescribeDomains` (**unconfirmed**: not shown on the AWS access page; open item O6) | the domain ARN | `opensearch.domain_arn` |
| `OpenSearchServerless` | `aoss:APIAccessAll` | the collection ARN | `opensearchserverless` |
| `VpcDelivery` | `ec2:CreateNetworkInterface`, `ec2:CreateNetworkInterfacePermission`, `ec2:DeleteNetworkInterface`, `ec2:DescribeNetworkInterfaces`, `ec2:DescribeSecurityGroups`, `ec2:DescribeSubnets`, `ec2:DescribeVpcAttribute`, `ec2:DescribeVpcs` | `*` (**wildcard**: AWS documents no narrower resource for these actions) | `network` is set |

Do not remove the VPC statement from a running stream: Firehose keeps using the network interfaces
it created. `permissions_boundary_arn` is passed to the role. The module adds no SCP, RCP or deny
guardrail.

Data access on the destination side is caller-owned: the OpenSearch domain access policy (and the
fine-grained access role mapping, including `es:ESHttp*` access for `role_arn`), the OpenSearch
Serverless data access policy, and cross-account bucket policies. The delivery role has no
`es:ESHttp*` statement: the policy example under "Grant Firehose access to a public OpenSearch
Service destination" on the access control page does not render (HTML and PDF guide, read
2026-12-18), so the actions and resources are not confirmed. Grant them in the domain access policy
until they are.

Secrets: the provider stores `password`, `hec_token`, `access_key` and similar arguments in state
with no write-only form, so the module has no such fields. Redshift and Splunk require `secret_arn`
(checked at plan); an HTTPS endpoint takes an optional `secret_arn`. Secret formats:
`{"username","password"}` for Redshift, `{"hec_token"}` for Splunk, `{"api_key"}` for HTTPS
endpoints. Terraform's object type conversion silently drops input fields the type does not
declare, so a caller who passes `password` gets no error, and the value is never sent or stored. The
unit tests assert that.

Deployer IAM (the role that runs `terraform apply`): `firehose:CreateDeliveryStream`,
`firehose:DeleteDeliveryStream`, `firehose:DescribeDeliveryStream`, `firehose:UpdateDestination`,
`firehose:StartDeliveryStreamEncryption`, `firehose:StopDeliveryStreamEncryption`,
`firehose:TagDeliveryStream`, `firehose:UntagDeliveryStream`, `firehose:ListTagsForDeliveryStream`,
`iam:PassRole` on the delivery role (`iam:PassedToService = firehose.amazonaws.com`),
`kms:CreateGrant` and `kms:DescribeKey` on `kms_key_arn`, plus the actions of the three child
modules.

Exposure and transport: HTTP endpoints must be `https://` (checked at plan); OpenSearch cluster and
collection endpoints must be `https://`. Redshift and Splunk endpoints outside a VPC must accept
Firehose's published CIDR ranges for the Region; the module cannot enforce that and creates no
security group rules. HTTP endpoints in a VPC are not supported by Firehose.

AWS security best practices:
<https://docs.aws.amazon.com/firehose/latest/dev/security-best-practices.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.17.0` (validated and tested on 1.16.0) |
| `hashicorp/aws` | `>= 6.75.0` (validated against 6.75.0) |

Child modules: `security/iam/role`, `observability/cloudwatch/log-group`,
`observability/cloudwatch/alarm`. No provider block and no `region` input: the calling stack owns
the Region.

## Usage Examples

### Minimal Working Example

```hcl
module "firehose" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "events"
  kms_key_arn = module.kms.arn

  destination = {
    extended_s3 = {
      s3 = { bucket_arn = module.bucket.arn }
    }
  }
}
```

### Complete Production Example

```hcl
module "firehose" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application              = "orders"
  environment              = "prod"
  name                     = "events"
  kms_key_arn              = module.kms.arn
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  destination = {
    extended_s3 = {
      s3 = {
        bucket_arn          = module.lake.arn
        prefix              = "events/customer=!{partitionKeyFromQuery:customer}/!{timestamp:yyyy/MM/dd}/"
        error_output_prefix = "errors/!{firehose:error-output-type}/!{timestamp:yyyy/MM/dd}/"
        buffering_size      = 128
      }
      file_extension       = ".parquet"
      dynamic_partitioning = { retry_duration = 600 }
      s3_backup_mode       = "Enabled"
      s3_backup            = { bucket_arn = module.raw.arn, prefix = "raw/", compression_format = "GZIP" }
      format_conversion = {
        deserializer = { open_x_json = {} }
        serializer   = { parquet = { compression = "SNAPPY" } }
        schema       = { database_name = "orders", table_name = "events" }
      }
    }
  }

  processing = {
    lambda = { function_arn = module.transform.qualified_arn, buffer_interval_seconds = 120 }
    processors = [{
      type       = "MetadataExtraction"
      parameters = { MetadataExtractionQuery = "{customer:.customer_id}", JsonParsingEngine = "JQ-1.6" }
    }]
  }

  logging = { retention_in_days = 30 }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { delivery_data_freshness = 600 }
  }
}
```

Composition `ingest` (Kinesis data stream to S3): pass the stream's `arn` as
`stream_source.kinesis_stream.stream_arn`, its key as `stream_source.kinesis_stream.kms_key_arn`,
and the bucket's `arn` as `destination.extended_s3.s3.bucket_arn`. The runnable examples are in
`examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the stream name. `^[A-Za-z0-9_.-]+$` | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only | `string` | **Required** | Yes |
| `name` | Component name. `^[A-Za-z0-9_.-]+$`; the stream name (with any WAF prefix) is at most 64 characters | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN (not an ID or alias) for the stream, S3 objects and the log group | `string` | **Required** | Yes |
| `destination` | Exactly one destination object; see Destination fields | `object({...})` | **Required** | Yes |
| `stream_source` | `kinesis_stream = { stream_arn, kms_key_arn }` for a Kinesis source; `{}` is Direct PUT | `object({...})` | `{}` | No |
| `processing` | `lambda` transform (qualified ARN) and built-in `processors` | `object({...})` | `{}` | No |
| `network` | `subnet_ids` and `security_group_ids` for VPC delivery to OpenSearch or OpenSearch Serverless | `object({...})` | `null` | No |
| `logging` | `retention_in_days` of the error log group | `object({...})` | `{ retention_in_days = 7 }` | No |
| `alarms` | `create`, `sns_topic_arn`, `disabled`, `thresholds` (standard 03 section 3.1) | `object({...})` | `{ create = false }` | No |
| `waf_logs_prefix` | Prefix the stream name with `aws-waf-logs-` for AWS WAF logging; Direct PUT only | `bool` | `false` | No |
| `permissions_boundary_arn` | IAM policy ARN set as the delivery role's permissions boundary | `string` | `null` | No |
| `tags` | Caller tags (at most 46); governance tags win | `map(string)` | `{}` | No |

### Destination fields

Every destination has an `s3` target object: `bucket_arn` (required), `prefix`,
`error_output_prefix`, `buffering_size` (1 to 128 MB, default 5; at least 64 on
`extended_s3.s3` while format conversion is enabled), `buffering_interval` (60 to
900 s, default 300), `compression_format` (`UNCOMPRESSED` default, `GZIP`, `ZIP`, `Snappy`,
`HADOOP_SNAPPY`; must stay `UNCOMPRESSED` on `extended_s3.s3` while format conversion is enabled, X16) and `cross_account` (default `false`; adds `s3:PutObjectAcl`).

| Destination | Fields (default) |
| --- | --- |
| `extended_s3` | `s3` (the delivery bucket), `custom_time_zone` (`UTC`), `file_extension`, `dynamic_partitioning = { retry_duration (300) }` (presence enables it), `s3_backup_mode` (`Disabled` or `Enabled`), `s3_backup` (S3 target), `format_conversion = { enabled (true), deserializer = { open_x_json or hive_json }, serializer = { parquet or orc }, schema = { database_name, table_name, catalog_id (caller account), version_id (LATEST) } }` |
| `redshift` | `cluster_jdbcurl`, `data_table_name`, `data_table_columns`, `copy_options`, `retry_duration` (3600), `secret_arn` (required), `secret_kms_key_arn`, `s3` (staging bucket), `s3_backup_mode` (`Disabled` or `Enabled`), `s3_backup` |
| `opensearch` | exactly one of `domain_arn` or `cluster_endpoint`, `index_name`, `index_rotation_period` (`OneDay`), `buffering_size` (5, 1 to 100), `buffering_interval` (300, 0 to 900), `retry_duration` (300), `s3_backup_mode` (`FailedDocumentsOnly` or `AllDocuments`), `s3` |
| `opensearchserverless` | `collection_arn`, `collection_endpoint`, `index_name`, `buffering_size` (5, 1 to 100), `buffering_interval` (300, 0 to 900), `retry_duration` (300), `s3_backup_mode` (`FailedDocumentsOnly` or `AllDocuments`), `s3` |
| `http_endpoint` | `url` (`https://` only), `name`, `content_encoding` (`NONE` or `GZIP`), `common_attributes` (map), `buffering_size` (5, 1 to 64), `buffering_interval` (300, 0 to 900), `retry_duration` (300), `s3_backup_mode` (`FailedDataOnly` or `AllData`), `secret_arn` (optional), `secret_kms_key_arn`, `s3` |
| `splunk` | `hec_endpoint`, `hec_endpoint_type` (`Raw` or `Event`), `hec_acknowledgment_timeout` (180, 180 to 600), `buffering_size` (5, 1 to 5), `buffering_interval` (60, 0 to 60), `retry_duration` (3600), `s3_backup_mode` (`FailedEventsOnly` or `AllEvents`), `secret_arn` (required), `secret_kms_key_arn`, `s3` |

`retry_duration` is 0 to 7200 s everywhere. `secret_kms_key_arn` falls back to `kms_key_arn`.

`processing.lambda`: `function_arn` (qualified: version, alias or `$LATEST`), `buffer_size_mb`
(0.2 to 3), `buffer_interval_seconds` (0 to 900), `number_of_retries` (whole number >= 0). Each is
sent only when set and different from the AWS default (1 MB, 256 KB for Splunk; 60 s; 3 retries):
the provider does not store default-valued processor parameters, so sending one would cause a
permanent diff. `processing.processors` is a list of `{ type, parameters }` with `type` one of
`RecordDeAggregation`, `Decompression`, `CloudWatchLogProcessing`, `MetadataExtraction`,
`AppendDelimiterToRecord` and parameter names `SubRecordType`, `Delimiter`, `CompressionFormat`,
`DataMessageExtraction`, `MetadataExtractionQuery`, `JsonParsingEngine`. Built-in processors are
sent in list order, followed by the Lambda processor.

### Plan-time validation

Each rule has an `expect_failures` test in `tests/unit.tftest.hcl`. Values unknown at plan are
checked by AWS at apply.

| Rule | Check |
| --- | --- |
| X1 | exactly one destination object |
| X3 | dynamic partitioning needs `!{partitionKeyFromQuery:...}` or `!{partitionKeyFromLambda:...}` in `prefix` and a non-empty `error_output_prefix` |
| X4 | Redshift staging `prefix` has no `!{` expression, no `error_output_prefix`, compression `UNCOMPRESSED` or `GZIP` |
| X5 | an `error_output_prefix` with expressions contains `!{firehose:error-output-type}` |
| X6 | OpenSearch sets exactly one of `domain_arn` or `cluster_endpoint` |
| X7 | `network` only with `opensearch` or `opensearchserverless` |
| X8 | Redshift and Splunk set `secret_arn` |
| X9 | `s3_backup_mode = "Enabled"` if and only if `s3_backup` is set (extended_s3, redshift) |
| X10 | format conversion has exactly one deserializer and one serializer |
| X11 | a Kinesis source sets its key ARN |
| X12 | the Lambda ARN is qualified |
| X13 | the HTTP endpoint URL is `https://` |
| X14 | `waf_logs_prefix` is not combined with a Kinesis source |
| X15 | with format conversion enabled, `extended_s3.s3.buffering_size` is at least 64 ([AWS](https://docs.aws.amazon.com/firehose/latest/dev/enable-record-format-conversion.html); AWS documents no such minimum for dynamic partitioning) |
| X16 | with format conversion enabled, `extended_s3.s3.compression_format` is `UNCOMPRESSED` (same AWS page) |
| Other | name pattern and 64-character stream name; key ARN form; ARN, subnet and security group ID patterns; buffering, retry and timeout ranges; enum values; tag count and characters; alarm keys |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Stream ID (the stream ARN) | No |
| `arn` | Stream ARN | No |
| `name` | Stream name | No |
| `role_arn` | Delivery role ARN | No |
| `kms_key_arn` | The caller's key, read back from the key check; never null | No |
| `log_group_name` | Error log group name | No |
| `log_group_arn` | Error log group ARN | No |
| `producer_policy_json` | IAM policy JSON for Direct PUT producers; null with a Kinesis source | No |
| `alarm_arns` | Map of alarm key to ARN; empty when alarms are off | No |

Not exported: `endpoint` (Firehose has none), a backup plan ARN (no backup plan), the whole stream,
`tags_all`.

## Alarm keys

Namespace `AWS/Firehose`, dimension `DeliveryStreamName`, period 300 s, 1 evaluation period,
missing data `notBreaching`. `<dest>` is `S3`, `Redshift`, `AmazonOpenSearchService`,
`AmazonOpenSearchServerless`, `HttpEndpoint` or `Splunk`. Only the 900 s data freshness threshold
is AWS guidance; the others are module choices pending sandbox data.

| Key | Metric (statistic) | Default | Present when |
| --- | --- | --- | --- |
| `delivery_data_freshness` | `DeliveryTo<dest>.DataFreshness` (Maximum) | >= 900 s | always |
| `delivery_success` | `DeliveryTo<dest>.Success` (Average; Minimum for HTTP endpoints) | < 1 | always |
| `destination_auth_failure` | `DeliveryTo<dest>.AuthFailure` (Sum) | >= 1 | OpenSearch or OpenSearch Serverless |
| `destination_delivery_rejected` | `DeliveryTo<dest>.DeliveryRejected` (Sum) | >= 1 | OpenSearch or OpenSearch Serverless |
| `throttled_records` | `ThrottledRecords` (Sum) | >= 1 | Direct PUT |
| `kms_key_access_denied` | `KMSKeyAccessDenied` (Sum) | >= 1 | Direct PUT |
| `kms_key_disabled` | `KMSKeyDisabled` (Sum) | >= 1 | Direct PUT |
| `kms_key_invalid_state` | `KMSKeyInvalidState` (Sum) | >= 1 | Direct PUT |
| `kms_key_not_found` | `KMSKeyNotFound` (Sum) | >= 1 | Direct PUT |
| `kms_dry_run_key_access_denied` | `KMSDryRunKeyAccessDenied` (Sum) | >= 1 | Direct PUT |
| `source_millis_behind_latest` | `KinesisMillisBehindLatest` (Maximum) | >= 900000 ms | Kinesis source |
| `processing_lambda_failures` | `ExecuteProcessing.Success` (Average) | < 1 | `processing.lambda` |
| `format_conversion_failed_records` | `FailedConversion.Records` (Sum) | >= 1 | `format_conversion` |
| `partition_count_exceeded` | `PartitionCountExceeded` (Maximum) | >= 1 | `dynamic_partitioning` |
| `backup_success` | `BackupToS3.Success` (Average) | < 1 | `s3_backup_mode` is `Enabled`, `AllDocuments`, `AllData` or `AllEvents` |

Keys in `alarms.disabled` and `alarms.thresholds` must come from this table. A key whose condition
is false creates no alarm. Each alarm's description says what to do when it fires.

## Quotas and limits

- One customer managed key can encrypt at most 500 streams; revoking or disabling it stops
  delivery, and Firehose drops records after 24 hours.
- `CreateDeliveryStream` and `UpdateDestination` are limited to 5 calls per second per account;
  run `terraform apply -parallelism=5` or lower in stacks with many streams.
- Streams per account and Region, Direct PUT throughput, and the dynamic partitioning active
  partition count are account quotas. They are not checked at plan. See
  <https://docs.aws.amazon.com/firehose/latest/dev/limits.html>.

## Known caveats

- Replacement (R1): `name`, `waf_logs_prefix`, the destination type, `stream_source`, `network`,
  enabling or disabling dynamic partitioning and the OpenSearch backup mode replace the stream.
  Replacement changes the ARN, which breaks WAF logging configurations and log subscriptions that
  reference it, and records still buffered in the old stream are lost. No `moved` block is
  provided; plan for it in `CHANGELOG.md`.
- Format conversion cannot be removed without replacing the stream; set
  `format_conversion.enabled = false` to stop it. Dynamic partitioning cannot be disabled in place.
- Partial create (R4): server-side encryption is applied by a second API call after the stream is
  created. If it fails, the stream is tainted and replaced on the next apply.
- IAM eventual consistency (R5): the delivery role and its policy are created in the same apply as
  the stream. If AWS rejects the role on first create, run `terraform apply` again. If the stack's
  key policy names `role_arn` (K3), create the stream first and add the role to the key policy in
  a later apply.
- Prefixes: the evaluated S3 error prefix is limited to 512 characters by AWS; only the 1024
  character configured limit is checked at plan. Of the AWS prerequisites of dynamic partitioning
  and format conversion, the format conversion buffer minimum (X15) and the `UNCOMPRESSED` rule (X16)
  are checked at plan; the processors are not, and AWS rejects a wrong combination at apply.
- `kms:GrantIsForAWSResource` (K2), source conditions on the role trust, the log stream each S3
  block writes to, the S3 Bucket Key encryption context and the alarm thresholds are recorded in
  `tests/sandbox/integration.tftest.hcl` for verification.
- CloudWatch Logs subscriptions to this stream need a caller-owned role and are not supported for
  OpenSearch destinations.
- Tag keys: Firehose allows `%` in tag keys, but the child modules do not, so `tags` accepts the
  intersection of both character sets.

## AWS references

- Developer guide: <https://docs.aws.amazon.com/firehose/latest/dev/what-is-this-service.html>
- Encryption: <https://docs.aws.amazon.com/firehose/latest/dev/encryption.html>
- Access control: <https://docs.aws.amazon.com/firehose/latest/dev/controlling-access.html>
- Secrets Manager: <https://docs.aws.amazon.com/firehose/latest/dev/using-secrets-manager.html>
- Monitoring metrics: <https://docs.aws.amazon.com/firehose/latest/dev/monitoring-with-cloudwatch-metrics.html>
- Error logging: <https://docs.aws.amazon.com/firehose/latest/dev/monitoring-with-cloudwatch-logs.html>
- S3 prefixes: <https://docs.aws.amazon.com/firehose/latest/dev/s3-prefixes.html>
- Dynamic partitioning: <https://docs.aws.amazon.com/firehose/latest/dev/dynamic-partitioning.html>
- Data transformation: <https://docs.aws.amazon.com/firehose/latest/dev/data-transformation.html>
- Retries and failure handling: <https://docs.aws.amazon.com/firehose/latest/dev/retry.html>
- VPC delivery: <https://docs.aws.amazon.com/firehose/latest/dev/vpc.html>
- Quotas: <https://docs.aws.amazon.com/firehose/latest/dev/limits.html>
- Security best practices: <https://docs.aws.amazon.com/firehose/latest/dev/security-best-practices.html>
- Well-Architected security and reliability pillars: <https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html>
