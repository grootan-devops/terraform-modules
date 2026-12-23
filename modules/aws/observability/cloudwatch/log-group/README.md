# AWS CloudWatch Log Group Module

Creates one encrypted CloudWatch log group, and everything that belongs to it: metrics from log lines, sending logs on,
masking of personal data, search indexes, structured logs and saved queries. Every service module of this repository uses
it for its own logs.

With only the required inputs it creates a log group that is encrypted with your key and keeps logs for 3 days.

### Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| lg[aws_cloudwatch_log_group.this]
  producers[producers] --> rp[aws_cloudwatch_log_resource_policy.this]
  transformerin[transformer] --> tr[aws_cloudwatch_log_transformer.this]
  mfin[metric_filters] --> mf["aws_cloudwatch_log_metric_filter.this[key]"]
  sfin[subscription_filters] --> sf["aws_cloudwatch_log_subscription_filter.this[key]"]
  dpin[data_protection] --> dp[aws_cloudwatch_log_data_protection_policy.this]
  ixin[index_policy] --> ix[aws_cloudwatch_log_index_policy.this]
  adin[anomaly_detector] --> ad[aws_cloudwatch_log_anomaly_detector.this]
  qin[saved_queries] --> q["aws_cloudwatch_query_definition.this[name]"]
  rp --> lg
  tr --> lg
  dp --> lg
  ix --> lg
  ad --> lg
  q --> lg
  mf --> lg
  sf --> lg
  lg -->|metrics| alarm[module.alarms]
  mf -->|metric| alarm
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudwatch_log_group.this` | Always | `log_group_name`, `retention_in_days`, `log_group_class`, `protection`, `encryption` |
| `aws_cloudwatch_log_stream.this["<name>"]` | One per entry | `log_streams` |
| `aws_cloudwatch_log_resource_policy.this[0]` | When asked | `producers` |
| `aws_cloudwatch_log_transformer.this[0]` | When asked | `transformer` |
| `aws_cloudwatch_log_metric_filter.this["<key>"]` | One per entry | `metric_filters` |
| `aws_cloudwatch_log_subscription_filter.this["<key>"]` | One per entry | `subscription_filters` |
| `aws_cloudwatch_log_data_protection_policy.this[0]` | When asked | `data_protection` |
| `aws_cloudwatch_log_index_policy.this[0]` | When asked | `index_policy` |
| `aws_cloudwatch_log_anomaly_detector.this[0]` | When asked | `anomaly_detector` |
| `aws_cloudwatch_query_definition.this["<name>"]` | One per entry | `saved_queries` |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | One per alarm | `alarms` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Logs for longer, or for ever | `retention_in_days`. `0` keeps them for ever |
| An alarm when a word appears in the logs | `metric_filters`, and `alarms` with a threshold for it |
| Logs in S3, OpenSearch or a Lambda function | `subscription_filters` |
| An AWS service that writes here itself | `producers` |
| Personal data hidden | `data_protection`. It hides only logs that arrive afterwards |
| Text logs as JSON, or fields renamed | `transformer` |
| Faster and cheaper searches | `index_policy` |
| To hear about unusual log lines | `anomaly_detector` |
| Cheaper storage for logs that you rarely read | `log_group_class = "INFREQUENT_ACCESS"` |

Only the class `STANDARD` supports `metric_filters`, `subscription_filters`, `transformer`, `index_policy` and
`anomaly_detector`. With another class they fail at plan.

#### Transformer steps

`transformer` is a list. Each step has one action, and the first is a parser.

| Action | Value |
| --- | --- |
| `parse_aws` | `cloudfront`, `postgres`, `route53`, `vpc` or `waf`: logs of that service |
| `parse_ocsf` | `CloudTrail`, `Route53Resolver`, `VPCFlow`, `EKSAudit` or `AWSWAF`, into the OCSF format |
| `parse_json` | `{ source, destination }`, or `{}` for the whole line |
| `parse_key_value` | `{ source, destination, field_delimiter, key_value_delimiter, key_prefix, non_match_value, overwrite }` |
| `csv` | `{ source, columns, delimiter, quote_character }` |
| `grok` | `{ match, source }` |
| `add_keys` | List of `{ key, value, overwrite }` |
| `copy_value`, `move_keys` | List of `{ source, target, overwrite }` |
| `rename_keys` | List of `{ key, rename_to, overwrite }` |
| `delete_keys`, `trim_string`, `lower_case_string`, `upper_case_string` | List of fields |
| `split_string` | List of `{ source, delimiter }` |
| `substitute_string` | List of `{ source, from, to }` |
| `type_converter` | List of `{ key, type }`: `integer`, `double`, `string` or `boolean` |
| `date_time_converter` | `{ source, target, match_patterns, source_timezone, target_timezone, target_format, locale }` |
| `list_to_map` | `{ source, key, value_key, target, flatten, flattened_element }` |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | To see the logs: `observability/cloudwatch/cross-account-observability`. To copy them: `subscription_filters` with the ARN of a CloudWatch Logs destination in the other account |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The key must be in the same Region |
| Copy it to other Regions | Not covered yet: AWS can do it with a centralization rule for the organization |

#### Argument coverage

Every argument of the ten resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_cloudwatch_log_group` | `name` | `log_group_name` |
| | `name_prefix` | Not an input: the name is always known |
| | `kms_key_id` | `encryption` and `kms_key_arn` |
| | `deletion_protection_enabled`, `skip_destroy` | Same name in `protection` |
| | `retention_in_days`, `log_group_class`, `tags` | Same name |
| `aws_cloudwatch_log_stream` | `name` | `log_streams` |
| `aws_cloudwatch_log_resource_policy` | `policy_document` | `producers` |
| `aws_cloudwatch_log_transformer` | `transformer_config` | `transformer` |
| `aws_cloudwatch_log_metric_filter` | All | `metric_filters` |
| `aws_cloudwatch_log_subscription_filter` | All | Same name in `subscription_filters` |
| `aws_cloudwatch_log_data_protection_policy` | `policy_document` | `data_protection` |
| `aws_cloudwatch_log_index_policy` | `policy_document` | `index_policy` |
| `aws_cloudwatch_log_anomaly_detector` | `anomaly_visibility_time` | `anomaly_detector.visibility_days` |
| | `kms_key_id` | The key of the log group |
| | All others | Same name in `anomaly_detector` |
| `aws_cloudwatch_query_definition` | `name`, `query_string` | `saved_queries` |

#### What Terraform does not show

- Settings for the whole account win over these: an account policy for retention, data protection or subscriptions.
- Whether a subscription delivers. Turn on [`alarms`](#alarms).

### Security & Compliance Guardrails

- **Encrypted with your key by default.** `encryption = "aws_key"` uses a key that AWS owns. AWS always encrypts logs, so
  there is no `off`.
- **The key is checked before the log group is created:** enabled, yours, symmetric, and in the same account and Region.
- `producers` may only write to this log group, and only for the accounts or ARNs that you name.
- Log lines can hold passwords and personal data. Limit who may read them, and use `data_protection`.

#### Key policy

The key must allow CloudWatch Logs, or creating the log group fails. The
[complete example](#complete-production-example) has both statements, for `key_policy_statements` of `security/kms`:

| Statement | Needed for |
| --- | --- |
| `logs`: service `logs.<Region>.amazonaws.com`, limited to the log groups of your account | The log group, and the anomaly detector reading it |
| `anomaly-detector`: the same service, limited to anomaly detectors | Only with `anomaly_detector.create = true` |

People and roles that read encrypted logs need `kms:Decrypt` on the key too.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | On by default with your key, see above. |
| Deletion protection | `protection.deletion_protection_enabled`, off by default. |
| Backup | AWS Backup does not support CloudWatch Logs. Keep logs with `retention_in_days`, or send a copy to S3 with `subscription_filters`. |
| High availability | CloudWatch Logs is Regional and managed by AWS. |
| Logging | This is the module for logs. Retention is always set: 3 days by default. |
| Alarms | Off by default: `alarms = { create = true }`. See [Alarms](#alarms). |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | `producers` allow AWS services to write, only to this log group. |
| Public access | Not public. |
| Secrets | `data_protection` can hide secrets in logs. |
| Cost | 3 days by default. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and CloudWatch Logs was on none of the AWS maintenance,
sunset or shutdown lists.

AWS charges for each GB that arrives, is stored and is searched. `anomaly_detector` is free, `data_protection`
is free for the Standard class and costs extra for each GB of Infrequent Access.

## Usage Examples

### Minimal Working Example

```hcl
module "log_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "orders"
  environment    = "prod"
  name           = "api"
  log_group_name = "/orders/prod/api"
  kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
}
```

### Complete Production Example

The logs of an API from start to end, with everything around them. All names and IDs are placeholders.

| Module | Shows |
| --- | --- |
| `kms`, `alerts` | The key with its policy for CloudWatch Logs, SNS and alarms, and the topic for the alarms |
| `archive_bucket`, `archive`, `live`, `send_logs_role` | Every log line to S3 through Firehose, errors to Kinesis, and the role for both |
| `log_group` | The API logs with every feature of the class `STANDARD` |
| `masking_audit`, `flow_logs` | Log groups that an AWS service writes to. `flow_logs` also goes to another account, where the CloudWatch Logs destination must allow this account |
| `debug_logs` | Cheaper logs without a key of yours, which stay in AWS after a destroy |

```hcl
provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "logs"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:*"] },
      ]
    }

    anomaly-detector = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
      ]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "StringLike", variable = "kms:EncryptionContext:aws-crypto-ec:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:anomaly-detector:*"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:logs:us-east-1:111122223333:anomaly-detector:*"] },
      ]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = ["111122223333"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:orders-prod-log-alerts" }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "log-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "archive_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "log-archive"
  kms_key_arn = module.kms.arn

  lifecycle_configuration = {
    rules = {
      keep-one-year = {
        transitions = [{ days = 90, storage_class = "GLACIER_IR" }]
        expiration  = { days = 365 }
      }
    }
  }

  logging = {
    create = true
    s3     = { target_bucket = "orders-prod-access-logs" }
  }
}

module "archive" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "log-archive"
  kms_key_arn = module.kms.arn

  destination = {
    extended_s3 = {
      s3 = {
        bucket_arn = module.archive_bucket.arn
        prefix     = "api/"
      }
    }
  }
}

module "live" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "live-logs"
  kms_key_arn = module.kms.arn
}

module "send_logs_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "send-logs"
  description      = "CloudWatch Logs sends the API logs to Firehose and Kinesis."
  trusted_services = ["logs.amazonaws.com"]
  trust_conditions = { "logs.amazonaws.com" = { source_arns = ["arn:aws:logs:us-east-1:111122223333:*"] } }

  inline_policies = {
    firehose = { json = module.archive.producer_policy_json }
    kinesis  = { json = module.live.producer_policy_json }
  }
}

module "masking_audit" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "orders"
  environment       = "prod"
  name              = "api-masking-audit"
  log_group_name    = "/aws/vendedlogs/orders/prod/api-masking-audit"
  kms_key_arn       = module.kms.arn
  retention_in_days = 365

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:logs:us-east-1:111122223333:*"]
    }
  }
}

module "log_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "orders"
  environment       = "prod"
  name              = "api"
  tags              = { Team = "payments" }
  log_group_name    = "/orders/prod/api"
  encryption        = "customer_key"
  kms_key_arn       = module.kms.arn
  retention_in_days = 90
  log_group_class   = "STANDARD"
  log_streams       = ["app", "audit"]

  protection = {
    deletion_protection_enabled = true
    skip_destroy                = false
  }

  transformer = [
    { parse_json = {} },
    { rename_keys = [{ key = "lvl", rename_to = "level" }] },
    { upper_case_string = ["level"] },
    { add_keys = [{ key = "service", value = "orders-api" }] },
    { type_converter = [{ key = "duration", type = "integer" }] },
    { delete_keys = ["debug"] },
  ]

  metric_filters = {
    errors = {
      pattern                   = "{ $.level = \"ERROR\" }"
      metric_name               = "ErrorCount"
      metric_namespace          = "Orders/Api"
      metric_value              = "1"
      default_value             = 0
      unit                      = "Count"
      apply_on_transformed_logs = true
    }

    duration = {
      pattern                   = "{ $.duration = * }"
      metric_name               = "Duration"
      metric_namespace          = "Orders/Api"
      metric_value              = "$.duration"
      dimensions                = { Route = "$.route" }
      unit                      = "Milliseconds"
      apply_on_transformed_logs = true
    }
  }

  subscription_filters = {
    archive = {
      destination_arn = module.archive.arn
      role_arn        = module.send_logs_role.arn
    }

    live_errors = {
      destination_arn           = module.live.arn
      role_arn                  = module.send_logs_role.arn
      filter_pattern            = "{ $.level = \"ERROR\" }"
      distribution              = "Random"
      emit_system_fields        = ["@aws.account", "@aws.region"]
      apply_on_transformed_logs = true
    }
  }

  data_protection = {
    create             = true
    description        = "Mask customer data."
    data_identifiers   = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress", "order_id"]
    audit_destinations = { cloudwatch_logs_log_group = module.masking_audit.name }

    custom_data_identifiers = {
      order_id = "ORD-[0-9]{8}"
    }
  }

  index_policy = {
    create = true
    fields = { requestId = {}, level = { type = "FACET" } }
  }

  anomaly_detector = {
    create               = true
    enabled              = true
    visibility_days      = 21
    evaluation_frequency = "FIFTEEN_MIN"
    filter_pattern       = "{ $.level = \"ERROR\" }"
  }

  saved_queries = {
    errors  = "fields @timestamp, @message | filter level = 'ERROR' | sort @timestamp desc | limit 50"
    slowest = "fields @timestamp, duration | sort duration desc | limit 20"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["live_errors_delivery_throttling"]

    thresholds = {
      errors_count            = 10
      incoming_bytes          = 5000000000
      incoming_events         = 1
      archive_delivery_errors = 100
      archive_forwarded_bytes = 1000000000
      emf_parsing_errors      = 1
      emf_validation_errors   = 1
    }
  }
}

module "flow_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "orders"
  environment    = "prod"
  name           = "flow-logs"
  log_group_name = "/aws/vendedlogs/orders/prod/flow-logs"
  kms_key_arn    = module.kms.arn
  transformer    = [{ parse_aws = "vpc" }]

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = ["111122223333"]
    }
  }

  subscription_filters = {
    security_account = {
      destination_arn = "arn:aws:logs:us-east-1:444455556666:destination:flow-logs"
    }
  }
}

module "debug_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "orders"
  environment       = "prod"
  name              = "debug"
  log_group_name    = "/orders/prod/debug"
  encryption        = "aws_key"
  log_group_class   = "INFREQUENT_ACCESS"
  retention_in_days = 30
  protection        = { skip_destroy = true }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `log_group_name` | Full name, often fixed by the service, such as `/aws/lambda/orders`. | `string` | `**Required**` | Yes |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Required with `customer_key`. | `string` | `null` | No |
| `retention_in_days` | Days to keep logs. `0` is for ever. | `number` | `3` | No |
| `log_group_class` | `STANDARD`, `INFREQUENT_ACCESS` or `DELIVERY`. | `string` | `"STANDARD"` | No |
| `protection` | `{ deletion_protection_enabled = false, skip_destroy = false }`. | `object({...})` | `{}` | No |
| `producers` | Label to `{ service, source_accounts = [], source_arns = [] }`. | `map(object({...}))` | `{}` | No |
| `log_streams` | Names of streams to create in advance. | `set(string)` | `[]` | No |
| `metric_filters` | Label to `{ pattern, metric_name, metric_value, metric_namespace = "<application>-<environment>-<name>", default_value = null, dimensions = {}, unit = "None", apply_on_transformed_logs = false }`. | `map(object({...}))` | `{}` | No |
| `subscription_filters` | Label to `{ destination_arn, filter_pattern = "", role_arn = null, distribution = null, emit_system_fields = null, apply_on_transformed_logs = false }`. At most 5. | `map(object({...}))` | `{}` | No |
| `data_protection` | `{ create = false, description, data_identifiers = [], audit_destinations = {}, custom_data_identifiers = {} }`. | `object({...})` | `{}` | No |
| `index_policy` | `{ create = false, fields = {} }`. A field is `{ type = "FIELD_INDEX" }` or `FACET`. | `object({...})` | `{}` | No |
| `anomaly_detector` | `{ create = false, enabled = true, visibility_days = null, evaluation_frequency = null, filter_pattern = null }`. | `object({...})` | `{}` | No |
| `transformer` | Steps, see [Transformer steps](#transformer-steps). At most 20. | `list(object({...}))` | `[]` | No |
| `saved_queries` | Name to query. | `map(string)` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the log group. | No |
| `arn` | ARN without `:*`. | No |
| `name` | Name, which waits for the log group. Used by service modules. | No |
| `kms_key_arn` | Key of the log group, or null. Used by service modules. | No |
| `log_stream_arns` | Name to ARN. | No |
| `metric_filter_names` | Label to name. | No |
| `subscription_filter_names` | Label to name. | No |
| `anomaly_detector_arn` | ARN, or null. | No |
| `alarm_arns` | Alarm key to ARN. Empty when alarms are off. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `log_group_name` | **Replaces the log group and deletes its logs** |
| `log_group_class` | No effect on an existing log group, because AWS may show another name for the class than the one you gave. Use `terraform apply -replace`, which deletes the logs |
| `kms_key_arn`, `encryption` | In place for the log group: old logs keep the old key, so do not delete it. Replaces the anomaly detector |
| `retention_in_days` to fewer days | AWS deletes the older logs |
| Destroying the module | Deletes the logs, unless `protection` says otherwise |

### Alarms

| You want | Set in `alarms` |
| --- | --- |
| All alarms | `create = true` |
| No alarms | Nothing, or `create = false` |
| All but one | `disabled = ["archive_delivery_throttling"]` |
| Another limit | `thresholds = { errors_count = 10 }` |
| A message | `sns_topic_arn`. The topic **and its KMS key** must allow `cloudwatch.amazonaws.com`, as in the [complete example](#complete-production-example) |

| Key | Goes off when | Default threshold |
| --- | --- | --- |
| `<subscription>_delivery_errors` | This many log lines did not arrive, in 5 minutes | 1 |
| `<subscription>_delivery_throttling` | The destination is too slow for this many lines, three times in a row | 1 |
| `transformation_errors` | `transformer` could not read this many lines, in 5 minutes | 1 |
| `anomalies` | `anomaly_detector` found this many of high priority, in 5 minutes | 1 |
| `<metric filter>_count` | The metric of the filter adds up to this, in 5 minutes | None: only with a threshold |
| `<subscription>_forwarded_bytes` | This many compressed bytes go to the destination in one hour | None: only with a threshold |
| `emf_parsing_errors` | This many log lines look like metrics, but CloudWatch cannot read them, in 5 minutes. Start with `1` if your app writes metrics into its logs | None: only with a threshold |
| `emf_validation_errors` | This many metrics in log lines have a wrong name, unit or dimension, in 5 minutes | None: only with a threshold |
| `incoming_bytes` | This many bytes arrive in one hour. Finds a debug setting before the bill does | None: only with a threshold |
| `incoming_events` | **Fewer** lines than this arrive in one hour. Finds an app that stopped | None: only with a threshold |

- A log group with only the required inputs has no alarm until you give a threshold.
- `<metric filter>_count` works for filters without `dimensions`. It reads the metric by its name. Leave `metric_namespace` out and each log
  group has its own metric; two log groups with the same namespace and `metric_name` are counted together. For an average or p99 use `observability/cloudwatch/alarm`.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| "The specified KMS key does not exist or is not allowed to be used" | The key policy does not allow CloudWatch Logs, or the key is in another Region | See [Key policy](#key-policy) |
| `ResourceAlreadyExistsException` | The service created the log group itself | Import it |
| Metrics stay empty | The filter reads the original line and not the transformed one | `apply_on_transformed_logs = true` |

### Sandbox test

`tests/sandbox` creates a key and one log group with every feature except subscriptions. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- The KMS key stays in "Pending deletion" for 7 days. Everything else costs nothing without logs.
- It works in any Region, in the standard partition only.

## AWS References

- Encryption: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html
- Anomaly detector and KMS: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/LogsAnomalyDetection-KMS.html
- Transformation: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CloudWatch-Logs-Transformation.html
- Log classes: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CloudWatch_Logs_Log_Classes.html
