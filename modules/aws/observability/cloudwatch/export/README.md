# AWS CloudWatch Export Module

Sends data out of AWS services and CloudWatch. It has two parts, and you can use one or both:

- **Log deliveries** send the logs of an AWS service, such as CloudFront, Bedrock or a load balancer, to a log group, an S3
  bucket, a Firehose stream or X-Ray.
- **Metric streams** send CloudWatch metrics to a Firehose stream within minutes, and from there to a bucket or a monitoring
  tool such as Datadog, Splunk or New Relic.

With only the required inputs it creates nothing. It works inside one account.

### Architecture & Managed Resources

```mermaid
flowchart LR
  res[Your AWS resource] --> src["aws_cloudwatch_log_delivery_source.this[label]"]
  src --> del["aws_cloudwatch_log_delivery.this[label]"]
  del --> dst["aws_cloudwatch_log_delivery_destination.this[label]"]
  dst --> targets[Log group, S3 bucket, Firehose or X-Ray]
  cw[CloudWatch metrics] --> stream["aws_cloudwatch_metric_stream.this[label]"]
  role["module.role[label]"] -->|role_arn| stream
  stream -->|firehose_arn| firehose[Your Firehose stream]
  stream -->|PublishErrorRate| alarm[module.alarms]
  alarm --> topic[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudwatch_log_delivery_source.this["<label>"]` | One per entry | `log_sources` |
| `aws_cloudwatch_log_delivery_destination.this["<label>"]` | One per entry | `log_destinations` |
| `aws_cloudwatch_log_delivery.this["<label>"]` | One per entry | `log_deliveries` |
| `aws_cloudwatch_metric_stream.this["<label>"]` | One per entry | `metric_streams` |
| `module.role["<label>"]`: `aws_iam_role` and one policy | One per metric stream | `metric_streams` |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | One per metric stream, with `alarms.create = true` | `alarms` |

Everything is named `<application>-<environment>-<name>-<label>`: at most 60 characters for logs and 225 for metric streams.
A role adds `-stream`. The log group, bucket and Firehose stream must exist already.

#### Choosing inputs

Logs:

| You need | Use |
| --- | --- |
| Logs that you can search | A log group: `log_destinations = { logs = { arn = <log group> } }` |
| Logs for years at a low price | An S3 bucket. `output_format = "parquet"` is good for Athena, but AWS charges for the conversion |
| Logs for another tool | A Firehose stream |
| Traces | `xray = true`, and a source with `log_type = "TRACES"` |
| Every finding of Security Hub | A source with `log_type = "SECURITY_FINDING_LOGS"` and a `resource_arn` that ends in `hubv2/*` |
| The same logs in two places | One source, two destinations and two deliveries |
| Fewer fields, and lower cost | `record_fields` in the delivery |
| Folders by date in the bucket | `s3.suffix_path`, for example `{yyyy}/{MM}/{dd}` |

Some services, such as VPC flow logs and Route 53 queries, have their own setting for logs and do not work here. The
[list of AWS](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-and-resource-policy.html) shows which
services support the method, as "V2 permissions". The log types are in the
[API reference](https://docs.aws.amazon.com/AmazonCloudWatchLogs/latest/APIReference/API_PutDeliverySource.html).

Metrics. **Each metric stream needs exactly one of the first three**, because AWS charges for each metric update. Start with
`include`.

| You need | Set in `metric_streams` |
| --- | --- |
| Some services, or some metrics | `include = { "AWS/SQS" = [], "AWS/EC2" = ["CPUUtilization"] }` |
| Everything but some | `exclude`, written the same way |
| Everything | `all_metrics = true` |
| p99 or other statistics | `additional_statistics`. Minimum, maximum, sum and count are always sent. With OpenTelemetry only percentiles work |
| The format that your tool asks for | `output_format` |
| A Firehose stream with your own KMS key | `firehose_kms_key_arn`, see [Permissions](#permissions) |
| To know when metrics do not arrive | `alarms` |

#### Metric stream fields

| Field | Meaning | Default |
| --- | --- | --- |
| `firehose_arn` | Firehose stream that receives the metrics: same account and Region, with direct PUT | Required |
| `firehose_kms_key_arn` | KMS key of that Firehose stream, if it is your own key | `null` |
| `include`, `exclude` | Namespace to metric names. `[]` means all of the namespace. At most 1,000 names, namespaces and metrics together | `{}` |
| `all_metrics` | Sends every metric | `false` |
| `output_format` | `json`, `opentelemetry1.0` or `opentelemetry0.7` | `"json"` |
| `additional_statistics` | List of `{ namespace, metric_names, statistics }`, at most 100 entries, each with up to 100 metrics and 20 statistics | `[]` |
| `include_linked_accounts` | Also sends metrics of linked accounts. Only in a monitoring account | `false` |
| `role` | `{ arn }` of your own role. The module then creates none | `null` |
| `managed_policy_arns` | ARNs of more policies for the role | `[]` |
| `permissions_boundary_arn` | Policy that limits the role | `null` |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Logs: not covered yet, a destination in another account needs a destination policy (`aws_cloudwatch_log_delivery_destination_policy`). Metrics: `include_linked_accounts = true` in a monitoring account sends the metrics of its linked accounts |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. For CloudFront logs always `us-east-1`. A metric stream sends only the metrics of its own Region |
| Copy it to other Regions | AWS has no copy for this. Use one call for each Region. All Firehose streams can write to one bucket |

#### Argument coverage

Every argument of the four resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_cloudwatch_log_delivery_source` | `name` | Built from the name and the label |
| | `resource_arn`, `log_type` | Same name in `log_sources` |
| `aws_cloudwatch_log_delivery_destination` | `name` | Built from the name and the label |
| | `delivery_destination_configuration` | `arn` in `log_destinations` |
| | `delivery_destination_type` | `xray` in `log_destinations`. AWS finds the other types from the ARN |
| | `output_format` | Same name in `log_destinations` |
| `aws_cloudwatch_log_delivery` | `delivery_source_name`, `delivery_destination_arn` | `source` and `destination` in `log_deliveries` |
| | `record_fields`, `field_delimiter` | Same name in `log_deliveries` |
| | `s3_delivery_configuration` | `s3` in `log_deliveries` |
| `aws_cloudwatch_metric_stream` | `name` | Built from the name and the label |
| | `name_prefix` | Not an input: the name is fixed |
| | `firehose_arn`, `output_format` | Same name in `metric_streams` |
| | `role_arn` | The role of the module |
| | `include_filter`, `exclude_filter` | `include`, `exclude` in `metric_streams` |
| | `statistics_configuration` | `additional_statistics` in `metric_streams` |
| | `include_linked_accounts_metrics` | `include_linked_accounts` in `metric_streams` |
| All | `tags` | `tags` |
| All | `region` | Not an input: the Region of the provider |

#### What this module cannot set

AWS has these settings, but provider 6.75.0 does not.

| Setting | What happens |
| --- | --- |
| Extra settings of a log source, such as `samplingRate` | AWS uses its defaults |
| Your own role for X-Ray | AWS uses the resource policy of X-Ray |
| Stop and start a metric stream | A new stream runs at once. Use `aws cloudwatch stop-metric-streams --names <name>`, or `start-metric-streams` |

#### What Terraform does not show

- Whether logs or metrics arrive. Look at the destination after some traffic, and turn on `alarms` for metric streams.
- The policies that AWS adds itself. See [Permissions](#permissions).
- What a metric stream will cost: the metric `MetricUpdate` in `AWS/CloudWatch/MetricStreams` counts the updates.

### Security & Compliance Guardrails

- **Everything must be in the account of the provider.** The plan fails for an ARN of another account. An S3 ARN has no
  account
  in it, so the module cannot check a bucket.
- Logs can hold IP addresses and personal data. Leave such fields out with `record_fields`.
- Metric names and dimensions leave CloudWatch. Check what your target may receive before you use `all_metrics`.
- Each metric stream has its own role. Only CloudWatch metric streams can use it, it can only write to its own
  `firehose_arn`,
  and it can use the key only through Firehose.
- The trust policy of that role has no `aws:SourceAccount` condition: the AWS documentation does not say that metric streams
  send it, and a condition that is not met would stop the stream.

#### Permissions

AWS adds the permission for its service `delivery.logs.amazonaws.com` to the destination when a log delivery is created, if
you may change that policy. If Terraform also manages the policy, the next apply removes it and **logs stop**. So put the
statement in your own policy first. The [complete example](#complete-production-example) has all of them.

| Destination | Put it in |
| --- | --- |
| Log group | `producers` of `observability/cloudwatch/log-group` |
| S3 bucket | The bucket policy: `s3:PutObject` on `<prefix>/AWSLogs/<account>/*`, with `aws:SourceAccount` and `aws:SourceArn`. CloudFront with your own prefix does not add `AWSLogs/<account>`. With `hive_compatible_path` some services write `AWSLogs/aws-account-id=<account>` |
| S3 bucket with your key | Also the key policy, for `delivery.logs.amazonaws.com` |
| Firehose | The tag `LogDeliveryEnabled = "true"` on the stream. AWS writes with its own role `AWSServiceRoleForLogDelivery` |
| Firehose with your key | Also the key policy, for that role. It has no KMS rights itself, and Firehose asks for them |
| X-Ray | The resource policy of X-Ray. You must also turn on Transaction Search |

For a metric stream with `firehose_kms_key_arn`, the policy of the key must allow the role too. `security/kms` does that
already:
it lets IAM policies of the account give access. For another key, use output `metric_stream_role_arns`.

Some services also ask for the right `<service>:AllowVendedLogDeliveryForResource` for the person or role that runs
Terraform.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Nothing is stored here, so there is no key. The destination encrypts the data. An S3 bucket with KMS needs **your own key**: with the key `aws/s3` the logs cannot be read. |
| Deletion protection | AWS has none for deliveries and metric streams. |
| Backup | Nothing to back up. |
| High availability | Managed by AWS in the Region. |
| Logging | This is the module for logs. CloudTrail records the calls, and Firehose logs its own errors. |
| Alarms | `<stream>_publish_errors`, off by default. AWS has no such metric for log deliveries here. See [Alarms](#alarms). |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | One role for each metric stream. Add rights with `managed_policy_arns`, limit it with `permissions_boundary_arn`, or bring your own with `role`. |
| Public access | Not public. |
| Secrets | None. |
| Cost | You pay for each GB and each metric. The destination decides how long data stays. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources was deprecated in the provider, and the module used none of their deprecated arguments.

What costs money:

| Part | You pay for |
| --- | --- |
| `log_deliveries` | Each GB delivered, also to S3 and Firehose, and extra for `parquet` |
| `metric_streams` | Each metric update, and more for `additional_statistics`. **`exclude` and `all_metrics` can cost a lot** |
| `alarms` | Each alarm |
| The destinations | Log group, bucket, Firehose, X-Ray and KMS key have their own prices |

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "us-east-1"
}

module "export" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/export?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "website"

  log_sources = {
    cdn = {
      resource_arn = "arn:aws:cloudfront::111122223333:distribution/E1A2B3C4D5E6F7"
      log_type     = "ACCESS_LOGS"
    }
  }

  log_destinations = {
    logs = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/shop/prod/cdn" }
  }

  log_deliveries = {
    cdn-logs = { source = "cdn", destination = "logs" }
  }
}
```

### Complete Production Example

Logs of a CloudFront distribution in three places, traces of a Bedrock knowledge base in X-Ray, and two metric streams,
with the
key, bucket, log group, Firehose streams and alarm topic they need. All names and IDs are placeholders.

- **This one costs money**, most of all the stream `archive`, which sends nearly every metric.
- `include_linked_accounts` is for a monitoring account. Leave it out in any other account.
- Turn on Transaction Search first, or the traces do not arrive.
- The bucket for access logs, `shop-prod-access-logs-0a1b2c3d`, must exist already. See `storage/s3` for what it needs.
- `AWSServiceRoleForLogDelivery` is the role that AWS uses for Firehose. AWS creates it with the first delivery to Firehose.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "export"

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

    log-delivery-to-bucket = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:logs:us-east-1:111122223333:delivery-source:*"] },
      ]
    }

    log-delivery-to-firehose = {
      principals = { AWS = ["*"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "kms:CallerAccount", values = ["111122223333"] },
        { test = "ArnEquals", variable = "aws:PrincipalArn", values = ["arn:aws:iam::111122223333:role/aws-service-role/delivery.logs.amazonaws.com/AWSServiceRoleForLogDelivery"] },
        { test = "StringEquals", variable = "kms:ViaService", values = ["firehose.us-east-1.amazonaws.com"] },
      ]
    }

    alarms-to-topic = {
      principals = { Service = ["cloudwatch.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"] },
      ]
    }

    topic = {
      principals = { Service = ["sns.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"] },
      ]
    }
  }
}

module "bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "export"
  kms_key_arn = module.kms.arn

  logging = {
    create = true
    s3     = { target_bucket = "shop-prod-access-logs-0a1b2c3d" }
  }

  policy_statements = {
    AllowLogDelivery = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/cdn/*"]
      principals        = [{ type = "Service", identifiers = ["delivery.logs.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:logs:us-east-1:111122223333:delivery-source:*"] },
      ]
    }
  }

  lifecycle_configuration = {
    rules = {
      delete-old-data = {
        expiration = { days = 365 }
      }
    }
  }
}

module "log_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "cdn"
  log_group_name    = "/aws/vendedlogs/shop/prod/cdn"
  retention_in_days = 30
  kms_key_arn       = module.kms.arn

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:logs:us-east-1:111122223333:*"]
    }
  }
}

module "firehose" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"
  for_each = {
    logs         = { LogDeliveryEnabled = "true" }
    tool-metrics = {}
    all-metrics  = {}
  }

  application = "shop"
  environment = "prod"
  name        = each.key
  kms_key_arn = module.kms.arn
  tags        = each.value

  destination = {
    extended_s3 = {
      s3 = {
        bucket_arn          = module.bucket.arn
        prefix              = "firehose/${each.key}/"
        error_output_prefix = "firehose-errors/${each.key}/"
      }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
  }
}

resource "aws_xray_resource_policy" "traces" {
  policy_name = "shop-prod-traces"
  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AWSLogDeliveryWrite"
      Effect    = "Allow"
      Principal = { Service = "delivery.logs.amazonaws.com" }
      Action    = "xray:PutTraceSegments"
      Resource  = "*"
      Condition = {
        StringEquals           = { "aws:SourceAccount" = "111122223333" }
        "ForAllValues:ArnLike" = { "logs:LogGeneratingResourceArns" = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678" }
        ArnLike                = { "aws:SourceArn" = "arn:aws:logs:us-east-1:111122223333:delivery-source:*" }
      }
    }]
  })
}

module "export" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/export?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "website"
  tags        = { Team = "web" }

  log_sources = {
    cdn = {
      resource_arn = "arn:aws:cloudfront::111122223333:distribution/E1A2B3C4D5E6F7"
      log_type     = "ACCESS_LOGS"
    }
    kb-traces = {
      resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678"
      log_type     = "TRACES"
    }
  }

  log_destinations = {
    search  = { arn = module.log_group.arn, output_format = "json" }
    archive = { arn = "${module.bucket.arn}/cdn", output_format = "parquet" }
    stream  = { arn = module.firehose["logs"].arn, output_format = "w3c" }
    traces  = { xray = true }
  }

  log_deliveries = {
    cdn-search = {
      source        = "cdn"
      destination   = "search"
      record_fields = ["date", "time", "c-ip", "cs-method", "cs-uri-stem", "sc-status"]
    }
    cdn-archive = {
      source      = "cdn"
      destination = "archive"
      s3          = { suffix_path = "{DistributionId}/{yyyy}/{MM}/{dd}", hive_compatible_path = true }
    }
    cdn-stream = {
      source          = "cdn"
      destination     = "stream"
      field_delimiter = "\t"
    }
    kb-traces = { source = "kb-traces", destination = "traces" }
  }

  metric_streams = {
    tool = {
      firehose_arn             = module.firehose["tool-metrics"].arn
      firehose_kms_key_arn     = module.kms.arn
      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-prod-metrics-extra"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"
      output_format            = "opentelemetry1.0"

      include = {
        "AWS/SQS"            = []
        "AWS/ApplicationELB" = ["RequestCount", "TargetResponseTime", "HTTPCode_Target_5XX_Count"]
      }

      additional_statistics = [
        {
          namespace    = "AWS/ApplicationELB"
          metric_names = ["TargetResponseTime"]
          statistics   = ["p50", "p99"]
        },
      ]
    }

    archive = {
      firehose_arn            = module.firehose["all-metrics"].arn
      firehose_kms_key_arn    = module.kms.arn
      output_format           = "json"
      exclude                 = { "AWS/EC2" = ["NetworkPacketsIn", "NetworkPacketsOut"], "AWS/Usage" = [] }
      include_linked_accounts = true
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = []
    thresholds    = { archive_publish_errors = 0.01 }
  }

  depends_on = [module.bucket, module.log_group, aws_xray_resource_policy.traces]
}

output "log_delivery_ids" {
  description = "ID of each log delivery."
  value       = module.export.log_delivery_ids
}

output "metric_stream_arns" {
  description = "ARN of each metric stream."
  value       = module.export.metric_stream_arns
}

output "alarm_arns" {
  description = "Alarm of each metric stream."
  value       = module.export.alarm_arns
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name, before the label. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `log_sources` | Label to `{ resource_arn, log_type }`. | `map(object({...}))` | `{}` | No |
| `log_destinations` | Label to `{ arn = null, xray = false, output_format = null }`. The format is `json`, `plain`, `w3c`, `raw` or `parquet`. | `map(object({...}))` | `{}` | No |
| `log_deliveries` | Label to `{ source, destination, record_fields = [], field_delimiter = null, s3 = null }`. `s3` is `{ suffix_path = null, hive_compatible_path = false }`. | `map(object({...}))` | `{}` | No |
| `metric_streams` | Label to a metric stream. See [Metric stream fields](#metric-stream-fields). | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `log_source_arns` | Label to the ARN of the delivery source. | No |
| `log_source_names` | Label to the name of the delivery source. | No |
| `log_destination_arns` | Label to the ARN of the delivery destination. | No |
| `log_delivery_ids` | Label to the ID of the delivery. | No |
| `log_delivery_arns` | Label to the ARN of the delivery. | No |
| `metric_stream_arns` | Label to the ARN of the metric stream. | No |
| `metric_stream_names` | Label to the name of the metric stream, the `MetricStreamName` dimension of its own metrics. | No |
| `metric_stream_role_arns` | Label to the ARN of the role that writes to Firehose. | No |
| `alarm_arns` | Alarm key to ARN. Empty when alarms are off. | No |

## Lifecycle and Recreation

No change here deletes data that was already delivered.

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` or a label | Replaces what has the name. Data in between is lost |
| `log_sources`: `resource_arn` or `log_type` | Replaces the source and its deliveries. Logs in between are lost |
| `log_destinations`: `output_format` | Replaces the destination and its deliveries |
| `log_destinations`: `arn` | In place within the same service, replaced for another one. AWS refuses it while a delivery uses the destination |
| `log_deliveries`: `source` or `destination` | Replaces the delivery |
| `log_deliveries`: other fields | In place |
| `metric_streams`: any field | In place. **A new `output_format` can break the target**, so change both together |

### Alarms

| You want | Set in `alarms` |
| --- | --- |
| All alarms | `create = true` |
| No alarms | Nothing, or `create = false` |
| All but one | `disabled = ["archive_publish_errors"]` |
| Another limit | `thresholds = { archive_publish_errors = 0.01 }` |
| A message | `sns_topic_arn`. The topic **and its KMS key** must allow `cloudwatch.amazonaws.com`, as in the [complete example](#complete-production-example) |

| Key | Goes off when | Default threshold |
| --- | --- | --- |
| `<stream>_publish_errors` | More than this share of updates did not reach Firehose, in two of three periods of 5 minutes. From 0 to below 1 | 0 |

Log deliveries have no alarm: AWS publishes no metric for them here.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `ConflictException` for a source | The resource already sends this log type, perhaps from the console | Import it, or delete the old one |
| `ConflictException` when `arn` changes | A delivery uses the destination | Use a new label for the new destination |
| `ValidationException` for `record_fields` | The log type needs certain fields | Add them, or leave the list empty |
| `AccessDeniedException` | The right `AllowVendedLogDeliveryForResource` is missing | See [Permissions](#permissions) |
| No logs arrive | The policy of the destination was replaced, or the key does not allow it | See [Permissions](#permissions) |
| Plan: "firehose_arn ... must be in account" | The Firehose stream is somewhere else | Create one here, and let Firehose deliver to the other place |
| Alarm `<stream>_publish_errors` starts | The role may not use the KMS key, or the Firehose stream is gone | See [Permissions](#permissions) |
| Some metrics are missing | AWS does not stream metrics that are more than two days old, or the metrics of S3 Storage Lens | Read them with the CloudWatch API |
| The first apply says a role cannot be assumed | The new role is not known everywhere yet | Apply again |

### Sandbox test

`tests/sandbox` creates a log group, a KMS key, a bucket and a Firehose stream. It sends the query logs of CloudWatch Logs
Insights to the log group and a few metrics to Firehose, then changes the stream and removes the delivery. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It costs a few cents. The KMS key stays 7 days, waiting for deletion.
- It fails if the account already delivers these query logs, and in Regions without metric streams.
- It does not test linked accounts, X-Ray, or whether data arrives.

## AWS References

- Log delivery: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-and-resource-policy.html
- Sources and log types: https://docs.aws.amazon.com/AmazonCloudWatchLogs/latest/APIReference/API_PutDeliverySource.html
- Logs to S3: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-infrastructure-V2-S3.html
- Logs to Firehose: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-infrastructure-V2-Firehose.html
- Traces to X-Ray: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-infrastructure-V2-XRayTraces.html
- Firehose with your key: https://docs.aws.amazon.com/firehose/latest/dev/encryption.html
- CloudFront logs: https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/standard-logging.html
- Metric streams: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Metric-Streams.html
- Role of a metric stream:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-metric-streams-trustpolicy.html
- Statistics: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-metric-streams-statistics.html
- Metrics of a stream:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-metric-streams-monitoring.html
