# AWS CloudWatch Log Group Module

Creates one CloudWatch Logs log group, encrypted with the caller's customer managed KMS key, with
its retention and log class. Optionally it owns the per-log-group children: a data protection
(masking) policy, a field index policy, an anomaly detector, metric filters, subscription filters,
pre-created log streams, and a log-group-scoped resource policy for AWS service producers. Service
modules call it to get a log group whose name their service fixes (for example
`/aws/lambda/<function>`).

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template; whether a table
is enough is a standard owner decision.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_cloudwatch_log_group.this` | `log_group.tf` | Always |
| `aws_cloudwatch_log_resource_policy.this` (resource scope, `resource_arn` = the log group) | `resource_policy.tf` | `producers` is non-empty |
| `aws_cloudwatch_log_data_protection_policy.this` | `data_protection.tf` | `data_protection.create = true` |
| `aws_cloudwatch_log_index_policy.this` | `index_policy.tf` | `index_policy.create = true` |
| `aws_cloudwatch_log_metric_filter.this[key]` | `metric_filter.tf` | One per `metric_filters` key |
| `aws_cloudwatch_log_subscription_filter.this[key]` | `subscription_filter.tf` | One per `subscription_filters` key |
| `aws_cloudwatch_log_stream.this[name]` | `log_stream.tf` | One per `log_streams` entry |
| `aws_cloudwatch_log_anomaly_detector.this` | `anomaly_detector.tf` | `anomaly_detector.create = true` |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_region.current`, `data.aws_partition.current` | `data.tf` | Always (inline key check) |
| `data.aws_cloudwatch_log_data_protection_policy_document.this` | `data.tf` | `data_protection.create = true` |

There is no top-level `create`; each optional child has its own switch or is an empty collection.

**Names.** The log group is named by `log_group_name`, which the calling service fixes. It is not
the rendered name, a recorded deviation from standard 12 because AWS services mandate their log
group names. The rendered name `<application>-<environment>-<name>` is the `Name` tag and the base
for child names: metric and subscription filters are `<rendered_name>-<key>`, the anomaly detector
is `<rendered_name>-anomaly`, and the data protection policy document is named `<rendered_name>`.
Log stream names are caller input. `application` and `name` may contain only letters, digits,
spaces and `_ . / = + - @` (the tag value character set without `:`, which filter names do not
allow), and the rendered name is limited to 256 characters (248 when the anomaly detector is on,
because `-anomaly` is appended), so the `Name` tag and every child name (at most 321 characters
against AWS's 512) are valid at plan.

**Tags.** `local.tags` (caller `tags` merged first, governance tags `Application`, `Environment`,
`Name`, `ManagedBy` last) on the log group and on the anomaly detector (with `Name` =
`<rendered_name>-anomaly`). The other children have no `tags` argument in the provider.

**Defaults** (the same in every environment; `environment` is a label only):

| Setting | Default | Notes |
| --- | --- | --- |
| `retention_in_days` | `7` | `0` means never expire and has no cost cap. Ignored for `DELIVERY`, where AWS fixes retention. An account-level retention policy overrides it. |
| `log_group_class` | `STANDARD` | Read at create only (see Known caveats). |
| `protection.deletion_protection_enabled` | `false` | Blocks `DeleteLogGroup` in AWS when `true`. |
| `protection.skip_destroy` | `false` | When `true`, destroy removes the group from state and leaves it, with its data, in AWS. |
| Every child | off | `create = false` or an empty map or set. |

**Class compatibility** (checked at plan; AWS log classes page):

| Feature | `STANDARD` | `INFREQUENT_ACCESS` | `DELIVERY` |
| --- | --- | --- | --- |
| Metric filters, subscription filters, field index policy, anomaly detector | Yes | Fails at plan | Fails at plan |
| Data protection, log streams, producers resource policy | Yes | Yes | Allowed at plan; not confirmed, sandbox (OQ13) |
| KMS (`kms_key_arn`) | Yes | Yes | Allowed at plan; not confirmed, sandbox (OQ13) |

**Alarms.** This module creates no alarms and has no `alarms` object (standard 3.1 exemption): a log
group is passive state. The service module that owns the workload builds alarm entries from this
module's outputs and passes them to `observability/cloudwatch/alarm`. Candidate keys, all off and
owned by the consumer:

| Key | Namespace | Metric | Dimensions | Suggested threshold |
| --- | --- | --- | --- | --- |
| `subscription_delivery_errors` | `AWS/Logs` | `DeliveryErrors` (Sum) | `LogGroupName`, `DestinationType`, `FilterName` | `>= 1` |
| `subscription_delivery_throttling` | `AWS/Logs` | `DeliveryThrottling` (Sum) | same | `>= 1` |
| `<metric_filters key>` | the filter's `metric_namespace` | the filter's `metric_name` | the filter's `dimensions` | set by the owning service |

AWS retries retryable delivery errors for up to 24 hours and does not retry
`AccessDeniedException` or `ResourceNotFoundException`; without an alarm those fail silently.
The `DestinationType` dimension values are not documented (OQ18).

**Backup and recovery.** No backup vault: AWS Backup does not list CloudWatch Logs as a supported
resource type (standard 3.2 exemption). The retention control is `retention_in_days` (default 7).
Destroying the log group deletes its data; `protection.skip_destroy` and
`protection.deletion_protection_enabled` guard against that. Export to S3 or a subscription to
Firehose is the caller's archive path.

**High availability.** CloudWatch Logs is regional by design and has no AZ setting, so there is no
`ha` object. The recovery path is the retention window and any subscription the caller sets.

### Security & Compliance Guardrails

- **Encryption at rest.** The log group and the anomaly detector are encrypted with `kms_key_arn`,
  which is required. There is no AWS owned or AWS managed key fallback. CloudWatch Logs accepts the
  key ARN only, so the input takes only the ARN form: `key/<36-character key ID>` or, for a
  multi-Region key, `key/mrk-<32 hex>`.
- **Inline key check** (`data.tf`, standard 3.3). Postconditions on `data.aws_kms_key.this`:
  the key is enabled; `key_manager = CUSTOMER`; `key_spec` in `["SYMMETRIC_DEFAULT"]` (CloudWatch
  Logs supports only symmetric keys); `key_usage = ENCRYPT_DECRYPT`; the key is in the caller's
  account; and, specific to this module, the key's partition and Region equal the provider's,
  because the logs service principal must be in the Region where the key is stored. The log group
  and the detector reference `data.aws_kms_key.this.arn`, so the check runs before they are
  created. When the key is created in the same apply, its ARN is unknown at plan and the check
  runs at apply instead. No data source returns a key policy, so the module cannot verify that the
  policy grants what the section [Caller key policy statements](#caller-key-policy-statements)
  lists.
- **Resource policy.** `producers` drives a module-written policy scoped to this log group:
  `logs:CreateLogStream` and `logs:PutLogEvents` only, on `<log-group-arn>:log-stream:*`, with
  `StringEquals aws:SourceAccount` and `ArnLike aws:SourceArn` (confused-deputy protection; each
  producer needs at least one). Only AWS service principals are accepted.
- **No IAM role** is created, so there is no `permissions_boundary_arn`. Subscription roles are
  caller-owned inputs. No guardrails (SCP, deny statements) are added.
- **Sensitive data.** Log events may contain secrets or personal data. `data_protection` audits and
  masks matching data for events ingested after the policy exists. Do not put secrets in tags,
  names or filter patterns; they appear in plans, billing and API responses. No input is marked
  sensitive because none carries a secret.
- **Plan-time validation** (standard 8.9). The limits in the input table and the combinations
  below fail at plan with a message naming the bad value. Limits that depend on the content of a
  filter pattern or on API rates are not checked (see [Quotas and limits](#quotas-and-limits)).
  Combinations:
  metric filters, subscription filters, index policy or anomaly detector with a class other than
  `STANDARD`; metric filter `dimensions` with `default_value`; subscription `role_arn` present for
  Lambda and Logs destinations or missing for Kinesis and Firehose; a Kinesis, Firehose or Lambda
  destination outside the caller's account or a Logs destination outside the log group's Region
  (preconditions); more than 5 subscription or 100 metric filters; the producers policy over
  51,200 characters and the data protection policy over 30,720 (preconditions); the key outside
  the log group's Region or partition (postcondition).
- AWS security guidance. CloudWatch Logs has no separate best-practices page; its security
  chapter is "Security in Amazon CloudWatch Logs"
  (<https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/security.html>), and the IAM guidance
  for the deployer and subscription roles is "Security best practices in IAM"
  (<https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html>).

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0**. The module declares no `provider` block and no
`region` input; the calling stack's provider sets the Region. The unit tests load and pass on
the latest Terraform release.

## Usage Examples

### Minimal Working Example

```hcl
module "log_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "orders"
  environment    = "dev"
  name           = "api"
  log_group_name = "/aws/lambda/orders-dev-api"
  kms_key_arn    = module.kms.arn
}
```

### Complete Production Example

```hcl
module "log_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "orders"
  environment    = "prod"
  name           = "api"
  log_group_name = "/aws/lambda/orders-prod-api"
  kms_key_arn    = module.kms.arn

  retention_in_days = 90
  log_group_class   = "STANDARD"

  protection = {
    deletion_protection_enabled = true
    skip_destroy                = true
  }

  tags = {
    Team = "payments"
  }

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = [aws_cloudwatch_log_delivery_source.api.arn]
    }
  }

  log_streams = ["audit"]

  metric_filters = {
    errors = {
      pattern          = "{ $.level = \"ERROR\" }"
      metric_name      = "ErrorCount"
      metric_namespace = "Orders/Api"
      metric_value     = "1"
      default_value    = 0
      unit             = "Count"
    }
  }

  subscription_filters = {
    central = {
      # Logs destination in the central account; it must be in this log group's Region.
      destination_arn = var.central_logs_destination_arn
    }
    kinesis = {
      destination_arn = aws_kinesis_stream.logs.arn
      role_arn        = aws_iam_role.cwl_to_kinesis.arn
      distribution    = "Random"
    }
  }

  data_protection = {
    create           = true
    data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress", "order_token"]
    custom_data_identifiers = {
      order_token = "ord_[a-z0-9]{16}"
    }
  }

  index_policy = {
    create = true
    fields = {
      RequestId = {}
      Route     = { type = "FACET" }
    }
  }

  anomaly_detector = {
    create               = true
    evaluation_frequency = "FIFTEEN_MIN"
  }
}
```

Runnable copies live in `examples/minimal` and `examples/complete`. Replace `<version>` with the
release tag your stack pins.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; part of the rendered name and the `Application` tag. Non-empty; letters, digits, spaces and `_ . / = + - @` only. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; part of the rendered name, the `Name` tag and child names. Non-empty; letters, digits, spaces and `_ . / = + - @` only. The rendered name is at most 256 characters (248 with the anomaly detector). | `string` | **Required** | Yes |
| `log_group_name` | Log group name fixed by the calling service. 1 to 512 characters of `A-Z a-z 0-9 . - _ / #`, not starting with `aws/`. ForceNew: a change replaces the group and deletes its data. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric KMS key ARN (ARN only, `key/<36-character key ID>` or `key/mrk-<32 hex>` for a multi-Region key, at most 256 characters) in the caller's account, Region and partition. | `string` | **Required** | Yes |
| `tags` | Additional tags. At most 46 entries; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and `_ . : / = + @ -`; keys must not start with `aws:`. Governance tags win. | `map(string)` | `{}` | No |
| `retention_in_days` | One of `0` (never expire), `1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653`. Not sent for `DELIVERY`. | `number` | `7` | No |
| `log_group_class` | `STANDARD`, `INFREQUENT_ACCESS` or `DELIVERY`. Create-time only. | `string` | `"STANDARD"` | No |
| `protection` | `deletion_protection_enabled`, `skip_destroy`. | `object({...})` | `{}` | No |
| `producers` | AWS service producers for the resource policy. Key `^[a-z][a-z0-9]{0,31}$` (Sid suffix). `service` an AWS service principal; at least one of `source_accounts` (12 digits) or `source_arns` (ARNs). | `map(object({...}))` | `{}` | No |
| `log_streams` | Stream names to pre-create; 1 to 512 characters without `:` or `*`. | `set(string)` | `[]` | No |
| `metric_filters` | Key `^[a-z][a-z0-9_]{0,63}$`; at most 100. `pattern` (at most 1,024), `metric_name` and `metric_namespace` (1 to 255, no `: * $`), `metric_value` (1 to 100), `default_value`, `dimensions` (at most 3, names and values 1 to 255 characters, not with `default_value`), `unit` (CloudWatch unit, default `None`), `apply_on_transformed_logs`. Needs `STANDARD`. | `map(object({...}))` | `{}` | No |
| `subscription_filters` | Key `^[a-z][a-z0-9_]{0,63}$`; at most 5. `destination_arn` (Kinesis stream, Firehose stream or Lambda function in the caller's account, or a Logs destination in the log group's Region), `filter_pattern` (at most 1,024, default all events), `role_arn` (required for Kinesis and Firehose, null for Lambda and Logs destinations), `distribution` (`Random` or `ByLogStream`; Kinesis only), `emit_system_fields` (`@aws.account`, `@aws.region`, `@source.log`), `apply_on_transformed_logs`. Needs `STANDARD`. | `map(object({...}))` | `{}` | No |
| `data_protection` | `create`, `description`, `data_identifiers` (managed identifier ARNs or `custom_data_identifiers` keys; at least 1 when `create`), `audit_destinations` (`cloudwatch_logs_log_group`, `firehose_delivery_stream`, `s3_bucket`, existing resources), `custom_data_identifiers` (name to regex; at most 10, key `^[a-z][a-z0-9_]{0,63}$`, regex 1 to 200 characters). | `object({...})` | `{}` | No |
| `index_policy` | `create`, `fields` (field name, at most 100 characters, to `{ type = "FIELD_INDEX" \| "FACET" }`; 1 to 20 when `create`). Rendered as `FieldsV2`. Needs `STANDARD`. | `object({...})` | `{}` | No |
| `anomaly_detector` | `create`, `enabled` (default `true`), `visibility_days` (7 to 90), `evaluation_frequency` (`ONE_MIN`, `FIVE_MIN`, `TEN_MIN`, `FIFTEEN_MIN`, `THIRTY_MIN`, `ONE_HOUR`), `filter_pattern` (at most 1,024). Needs `STANDARD`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Log group ID (equals its name). | No |
| `arn` | Log group ARN without the `:*` suffix. IAM statements for `logs:PutLogEvents` append `:*` themselves. | No |
| `name` | Log group name. | No |
| `kms_key_arn` | The caller's key, read back from the log group's `kms_key_id`. Never null. | No |
| `log_stream_arns` | Map of stream name to ARN; `{}` when `log_streams` is empty. | No |
| `metric_filter_names` | Map of `metric_filters` key to filter name; `{}` when empty. | No |
| `subscription_filter_names` | Map of `subscription_filters` key to filter name; `{}` when empty. | No |
| `anomaly_detector_arn` | Detector ARN; null when `anomaly_detector.create = false`. | No |

There is no `role_arn` (no role), no `alarm_arns` (no alarms), no `endpoint` and no
`backup_plan_arn`.

## Caller key policy statements

The module never changes the key policy. Add these when you create the key with `security/kms`.
`<region>` is the log group's Region (the key must be in it), `<account>` the account ID.

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| K1 | `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` (AWS writes `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:Describe*`; `security/kms` takes exact names, so the wildcards are expanded) | `kms:EncryptionContext:aws:logs:arn` = `arn:aws:logs:<region>:<account>:log-group:<log_group_name>` (no `:*`) | One `service_principals` entry per log group: `{ service = "logs.<region>.amazonaws.com", actions = [...], encryption_context = { "aws:logs:arn" = "<exact ARN>" } }` |
| K2 | The role that runs Terraform (`CreateLogGroup` with a key, `AssociateKmsKey`) | `kms:DescribeKey` | AWS adds `kms:ViaService = logs.<region>.amazonaws.com` | `key_user_arns` (broader: no `ViaService` condition) or the role's IAM policy |
| K3 | Roles that write or read encrypted events (`PutLogEvents`, `GetLogEvents`, `FilterLogEvents`, `StartQuery`) | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey` | `kms:ViaService = logs.<region>.amazonaws.com` | `key_user_arns`. Whether `decrypt_only_arns` is enough for readers is not documented (OQ20). |
| K4 | `logs.<region>.amazonaws.com`, only when `anomaly_detector.create = true` | See below | See below | **Not expressible in `security/kms` yet. Write it by hand.** |

AWS's account-wide K1 form (`ArnLike kms:EncryptionContext:aws:logs:arn` =
`arn:aws:logs:<region>:<account>:*`) is not expressible in `security/kms`, which renders encryption
context with `StringEquals`; use one K1 entry per log group.

**K4, anomaly detector (manual).** The detector ARN is unknown before creation, so AWS requires
wildcard encryption-context conditions that `security/kms` cannot render (OQ7). Until it can, a
caller that turns on the detector must add these statements to the key policy by hand (for example
in a key policy it manages itself), from the AWS page
<https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/LogsAnomalyDetection-KMS.html>:

```json
[
  {
    "Effect": "Allow",
    "Principal": { "Service": "logs.<region>.amazonaws.com" },
    "Action": ["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey*"],
    "Resource": "*",
    "Condition": {
      "StringEquals": { "aws:SourceAccount": "<account>" },
      "StringLike": { "kms:EncryptionContext:aws:logs:arn": "arn:aws:logs:<region>:<account>:anomaly-detector:*" },
      "ArnLike": { "aws:SourceArn": "arn:aws:logs:<region>:<account>:anomaly-detector:*" }
    }
  },
  {
    "Effect": "Allow",
    "Principal": { "Service": "logs.<region>.amazonaws.com" },
    "Action": "kms:DescribeKey",
    "Resource": "*",
    "Condition": { "StringEquals": { "aws:SourceAccount": "<account>" } }
  },
  {
    "Effect": "Allow",
    "Principal": { "Service": "logs.<region>.amazonaws.com" },
    "Action": ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*"],
    "Resource": "*",
    "Condition": {
      "StringEquals": { "aws:SourceAccount": "<account>" },
      "StringLike": { "kms:EncryptionContext:aws-crypto-ec:aws:logs:arn": "arn:aws:logs:<region>:<account>:anomaly-detector:*" },
      "ArnLike": { "aws:SourceArn": "arn:aws:logs:<region>:<account>:anomaly-detector:*" }
    }
  }
]
```

The detector's key cannot be changed: a new `kms_key_arn` replaces the detector.

**Key operations** (AWS KMS for Logs page): association takes up to five minutes to take effect.
Changing `kms_key_arn` is an in-place `AssociateKmsKey`; earlier events stay encrypted with the old
key, which must stay enabled for the retention period. Revoking access or deleting the key makes
encrypted events unreadable. AWS recommends one key per log group.

**Ordering.** Pass `module.kms.arn` so the key and its policy exist before the log group. When a
key policy names a role created in the same apply, the first apply can fail with an invalid
principal error (IAM eventual consistency, standard 05); run the apply again.

## Integrations

| Integration | What the caller provides |
| --- | --- |
| Vended logs (`delivery.logs.amazonaws.com`) or another AWS service writing here | A `producers` entry. AWS may also add its own policy when the deploying identity has `logs:PutResourcePolicy` (OQ14). |
| Lambda subscription | A function in the caller's account. `aws_lambda_permission` for `logs.amazonaws.com`, `lambda:InvokeFunction`, `source_arn = "<arn>:*"`, `source_account`. Create it before the filter. A module-level `depends_on` on this module works but defers every data source in it to apply: `kms_key_id` and the other key-derived values are unknown in that plan, and the inline key check runs at apply. Prefer creating the permission in an earlier apply. No `role_arn`, and the only destination for which the deployer needs no `iam:PassRole`. |
| Kinesis or Firehose subscription | A stream in the caller's account (checked at plan). A caller-owned role trusted by `logs.amazonaws.com` with `ArnLike aws:SourceArn = arn:aws:logs:<region>:<account>:*`, allowing `kinesis:PutRecord` or `firehose:PutRecord` on the stream. `distribution` applies to Kinesis only. The deployer needs `iam:PassRole`. |
| Cross-account subscription | The receiving account's CloudWatch Logs destination ARN, in the log group's Region (checked at plan), as `destination_arn`; no `role_arn`. The deployer still needs `iam:PassRole` (PutSubscriptionFilter requires it for every destination except Lambda). |
| Data protection audit findings | Existing log group, Firehose stream or S3 bucket names in `audit_destinations`. |
| Alarms on metric filters | Pass `metric_namespace` and `metric_name` to `observability/cloudwatch/alarm`. |
| Log transformer, V2 delivery, account policies | Separate modules (see Ownership and lifecycle boundaries); they take this module's `arn` or `name`. |

**Deployer IAM.** Core: `logs:CreateLogGroup`, `DeleteLogGroup`, `DescribeLogGroups`,
`PutRetentionPolicy`, `DeleteRetentionPolicy`, `AssociateKmsKey`, `DisassociateKmsKey`,
`PutLogGroupDeletionProtection`, `TagResource`, `UntagResource`, `ListTagsForResource`,
`ListTagsLogGroup`, `TagLogGroup`, `UntagLogGroup`. Children: `logs:PutDataProtectionPolicy`,
`GetDataProtectionPolicy`, `DeleteDataProtectionPolicy`, `PutIndexPolicy`, `DescribeIndexPolicies`,
`DeleteIndexPolicy`, `PutMetricFilter`, `DescribeMetricFilters`, `DeleteMetricFilter`,
`PutSubscriptionFilter`, `DescribeSubscriptionFilters`, `DeleteSubscriptionFilter`,
`CreateLogStream`, `DescribeLogStreams`, `DeleteLogStream`, `PutResourcePolicy`,
`DescribeResourcePolicies`, `DeleteResourcePolicy`, `CreateLogAnomalyDetector`,
`GetLogAnomalyDetector`, `UpdateLogAnomalyDetector`, `DeleteLogAnomalyDetector`,
`ListLogAnomalyDetectors`. Also `iam:PassRole` for every subscription destination except Lambda
(Kinesis, Firehose and Logs destinations; PutSubscriptionFilter) and `kms:DescribeKey` on the key. `logs:DescribeResourcePolicies` and `logs:DescribeLogGroups` need
`Resource: "*"` (read APIs without resource scoping, as in AWS's own example); the module itself
writes no wildcard action.

## Quotas and limits

From <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/cloudwatch_limits_cwl.html> and the
API reference:

| Limit | Value | Enforced at plan |
| --- | --- | --- |
| Metric filters per log group | 100 (not adjustable) | Yes |
| Subscription filters per log group | 5 | Yes |
| Tags per log group | 50 (module allows 46 caller tags) | Yes |
| Resource policy size | 51,200 characters | Yes (precondition) |
| Data protection policy size | 30,720 characters | Yes (precondition) |
| `CreateLogGroup` | 10 requests per second (adjustable) | No |
| `AssociateKmsKey` | 5 per second | No |
| `PutMetricFilter`, `PutSubscriptionFilter`, `PutRetentionPolicy`, `PutDataProtectionPolicy` | 5 per second (not adjustable) | No |
| `CreateLogStream` | 50 per second | No |
| Regular expressions in one metric or subscription filter pattern | 2 | No (pattern content is not parsed) |
| Regular expressions across filter patterns per log group | 5 | No (pattern content is not parsed) |

Lower `terraform apply -parallelism` when one stack creates many log groups. Metric filters bill
as custom metrics; high-cardinality dimensions can create many metrics, and AWS may disable a
filter that emits more than 1,000 name and value pairs in an hour.

## Failure modes

| What fails | Terraform error? | Operator action |
| --- | --- | --- |
| Key policy lacks K1 | Possibly at create (OQ17), otherwise writes fail | Add K1 for this log group ARN |
| Key disabled or deleted later | No; events become unreadable | Re-enable the key; data under a deleted key is lost |
| Lambda permission missing, wrong role trust, destination throttling | No; `DeliveryErrors` rises | Alarm on `DeliveryErrors`; fix the permission or role |
| Log group already exists (created by the service first) | Yes, `ResourceAlreadyExistsException` | Import it, or create the group before the service writes (OQ15) |
| Account-level retention or transformer policy | No; it overrides this module | Change the account policy (`logs-account` module) |

## Ownership and lifecycle boundaries

Owned: the log group and the children listed above. Referenced: the KMS key, subscription
destinations and roles, audit destinations, Lambda permissions. Not in this module, by design:

| Resource | Where it belongs |
| --- | --- |
| `aws_cloudwatch_log_account_policy`, account-scoped `aws_cloudwatch_log_resource_policy`, `aws_cloudwatch_log_storage_tier_policy` | `observability/cloudwatch/logs-account` (later task) |
| `aws_cloudwatch_log_delivery`, `_delivery_source`, `_delivery_destination`, `_delivery_destination_policy` | `observability/cloudwatch/log-delivery` (later task) |
| `aws_cloudwatch_log_destination`, `_destination_policy` | `observability/cloudwatch/log-destination` (later task) |
| `aws_cloudwatch_log_transformer` | `observability/cloudwatch/log-transformer` (later task) |
| `aws_cloudwatch_query_definition`, `aws_cloudwatch_log_s3_table_integration_source` | Task 5.19 `observability/cloudwatch/observability` |

**Recreation.** `log_group_name` and every child name (filter keys, stream names) are ForceNew:
renaming one replaces it, and replacing the log group deletes its events. Renaming a map key
recreates that child. No `moved` blocks are provided (standard 05).

## Deviations from the standard

| Standard | Rule | This module | Reason |
| --- | --- | --- | --- |
| 12 | Resource names are the rendered `<application>-<environment>-<name>` | The log group is named by `log_group_name`; the rendered name is the `Name` tag and the base of child names | AWS services mandate their log group names (for example `/aws/lambda/<function>`) |
| 02; 03 section 3.7 | Settings are grouped into one typed object per concern; flat variables are for identity and `kms_key_arn`. Standard 3.7 names the retention default `logging.retention_in_days` | `retention_in_days` and `log_group_class` are flat inputs | They are the log group's own primary settings, named in the plan interface for every calling service module; decision recorded in spec section 0 |
| 03 section 3.3 | Five key postconditions | A sixth checks the key's Region and partition | The logs service principal must be in the key's Region (AWS KMS for Logs page) |
| 03 section 3.3 | `kms_key_arn` pattern `key/[0-9a-f-]+` (or a key ID) | ARN only; `key/<36-character key ID>` or `key/mrk-<32 hex>` | CloudWatch Logs takes only the key ARN; the standard's pattern rejects multi-Region key ARNs. The standard pattern is narrower and needs an owner change (recorded in the spec) |

## Known caveats

- **Class is create-time only (OQ2).** AWS renamed `INFREQUENT_ACCESS` to `ESSENTIALS` and read
  APIs may return `ESSENTIALS`. The provider stores the read value on a ForceNew field, which could
  plan a replacement. The module sets `lifecycle { ignore_changes = [log_group_class] }`, so a
  changed `log_group_class` input has no effect on an existing group. To change the class, run
  `terraform apply -replace='module.<name>.aws_cloudwatch_log_group.this'`; this deletes the
  group's events. `ESSENTIALS` itself is not accepted until the provider supports it (OQ3).
- **Class checks (OQ4).** AWS documents metric filters, subscription filters, field indexes and
  anomaly detection as Standard-only; whether the API rejects them on other classes is not yet
  confirmed in a sandbox (`DELIVERY` is inferred). The plan-time checks stay until it is.
- **Subscription destinations (OQ10).** The role rule (required for Kinesis and Firehose, absent
  for Lambda and Logs destinations) and the Firehose destination are inferred from the AWS pages.
- **`DELIVERY` class (OQ13).** AWS fixes retention (the docs say one or two days); the module sends
  no retention. AWS does not state whether a `DELIVERY` group accepts a KMS key, a data protection
  policy, pre-created log streams or a resource policy. The module allows them at plan; they are
  not confirmed and are checked in the sandbox test.
- **Resource policy form (OQ14).** The `<arn>:log-stream:*` resource comes from the AWS V2 vended
  logs example.
- **Anomaly detector key policy (OQ7).** See K4: it must be written by hand today.
- **Tag-only updates and `default_tags` merge (OQ22)** are not yet observed in a sandbox.

## Tests

- `tests/unit.tftest.hcl`: runs with `mock_provider "aws"` only (no AWS calls). Plan runs for
  defaults, tag merge, environment as a label, retention values, each class, protection and every
  child; one `expect_failures` run per validation, precondition and key postcondition. Two
  `command = apply` runs at the end, still under the mock, read computed values (ARNs, IDs) and
  check that output keys equal input keys. Loads and passes on the latest Terraform release.
- `tests/sandbox/integration.tftest.hcl`: real AWS, sandbox account only, not run in CI by default
  (`terraform test -test-directory=tests/sandbox -var kms_key_arn=<arn>`; needs Terraform `>= 1.11` for
  run-block `state_key`). It covers OQ2, OQ12,
  OQ13 (including data protection, log streams and a resource policy on `DELIVERY`), OQ14 and OQ17 and lists the manual checks for OQ4, OQ10, OQ18 and OQ22.

## AWS references

- CreateLogGroup, PutRetentionPolicy, AssociateKmsKey, PutResourcePolicy, PutMetricFilter,
  MetricTransformation, PutSubscriptionFilter, CreateLogStream, PutDataProtectionPolicy,
  PutIndexPolicy, CreateLogAnomalyDetector:
  <https://docs.aws.amazon.com/AmazonCloudWatchLogs/latest/APIReference/>
- Log classes: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CloudWatch_Logs_Log_Classes.html>
- Encrypt log data with AWS KMS: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html>
- Anomaly detection and KMS: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/LogsAnomalyDetection-KMS.html>
- Masking sensitive data: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/mask-sensitive-log-data.html>
- Field indexing: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CloudWatchLogs-Field-Indexing.html>
- Subscriptions: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/SubscriptionFilters.html>,
  <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CrossAccountSubscriptions.html>
- Vended logs permissions: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-infrastructure-V2-CloudWatchLogs.html>
- Delivery metrics: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CloudWatch-Logs-Monitoring-CloudWatch-Metrics.html>
- Quotas: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/cloudwatch_limits_cwl.html>
- Confused-deputy prevention: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/cross-service-confused-deputy-prevention.html>
- AWS Backup supported services: <https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html>
