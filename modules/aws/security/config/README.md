# AWS Config Module

Creates the AWS Config recorder for one Region, its delivery channel to a caller-owned S3 bucket
encrypted with the caller's customer managed KMS key, the recorder role the module owns, and any
number of AWS managed Config rules. Recording is switched on by the module. The module writes no
bucket policy: it outputs the statements the delivery bucket needs, and `storage/s3/standard` applies them.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0 (spec:
`docs/superpowers/specs/aws/management-config.md`).

### Architecture & Managed Resources

![AWS Config architecture](docs/architecture.svg)

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_config_configuration_recorder.this` | Owned | Always created. Named `<application>-<environment>-<name>`. |
| `aws_config_delivery_channel.this` | Owned | Always created. Snapshot delivery frequency, optional SNS topic. |
| `aws_config_configuration_recorder_status.this` | Owned | Always created with `is_enabled = true`. |
| `aws_config_config_rule.this` (for each `rules` entry) | Owned | AWS managed rules. Named `<rendered name>-<key>`. |
| `aws_iam_role.recorder`, its AWS managed policy attachment and inline `delivery` policy | Owned | The recorder role. Trust is `config.amazonaws.com` with `aws:SourceAccount`. The inline policy covers the delivery prefix, the key and the optional topic. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_partition.current` | Read | The inline key check (standard 03 section 3.3). |
| Delivery bucket | Referenced | Created with `storage/s3/standard`. This module sees only its name. |
| KMS key and key policy | Referenced | Created with `security/kms`. The module creates no key, alias or grant. |

Deferred: aggregators (organization or multi-account), conformance packs, remediation actions, custom
rules (Lambda or Guard), recording mode overrides.

AWS Config allows one recorder per Region per account. Two stacks that manage the recorder in the same Region
conflict. Use a single stack per Region, or deploy this module in one stack only.

### Security & Compliance Guardrails

- **Encryption.** Snapshots and history are encrypted with `kms_key_arn` (the delivery channel's
  `s3_kms_key_arn`). The key policy must grant the recorder role `kms:Decrypt` and `kms:GenerateDataKey`
  (the module's inline policy also asks for them, and the key policy must allow the role). The caller writes
  the key policy when it creates the key.
- **Least privilege.** The recorder role writes only under `AWSLogs/<account>/Config/` in the delivery
  prefix. It reads the recorded resources through the AWS managed policy `AWS_ConfigRole`.
- **Bucket policy.** Two statements: `ConfigBucketPermissionsCheck` and `ConfigBucketDelivery`, both
  conditioned on `aws:SourceAccount`. The bucket policy is written by `storage/s3/standard` through `policy_statements`.
- **Ordering.** The bucket must exist before the delivery channel is created. The recorder role's policy
  is attached before the recorder starts. Rules wait for recording to start.
- **IAM eventual consistency.** A first apply that creates the key policy and the role in the same run can
  fail with an invalid-principal error on the key policy. Re-run the apply after the role exists (standard 05).
- **Logging.** Delivery to the bucket is the log. No CloudWatch log group is created (standard 3.7).
- **Alarms.** None. AWS Config publishes no CloudWatch metric in the provider's documented set. Compliance
  state is read from `rule_arns` and the AWS Config console or API.
- **Quotas.** Config rules and recorders per account and Region are listed on the AWS Config quotas page
  (https://docs.aws.amazon.com/config/latest/developerguide/configlimits.html). The module does not check them.
- **Security best practices.** AWS Config security guidance:
  https://docs.aws.amazon.com/config/latest/developerguide/security-best-practices.html

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

Pin the `?ref=` to a release tag.

### Minimal Working Example

[examples/minimal/main.tf](examples/minimal/main.tf)

```hcl
module "config" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/config?ref=<version>"

  application          = "shop"
  environment          = "dev"
  name                 = "baseline"
  kms_key_arn          = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  delivery_bucket_name = "shop-dev-config-logs"
}
```

### Complete Production Example

[examples/complete/main.tf](examples/complete/main.tf). It wires the delivery bucket through `storage/s3/standard`,
adds an SNS topic and four managed rules.

```hcl
module "config_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  # ...
  policy_statements = module.config.bucket_policy_statements
}
```

Set `delivery_bucket_name` to the bucket's name literally, as the example does. Passing the bucket module's
output would create a cycle, because the bucket policy depends on this module's outputs.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application name, first part of the names and the Application tag. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name part. The rendered name must be at most 87 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID of the customer managed KMS key for the delivery. Aliases are rejected. | `string` | **Required** | Yes |
| `delivery_bucket_name` | Name of the delivery bucket created with `storage/s3/standard`. | `string` | **Required** | Yes |
| `delivery_key_prefix` | Optional prefix inside the bucket. No leading or trailing slash. | `string` | `null` | No |
| `sns_topic_arn` | Optional SNS topic for change notifications. | `string` | `null` | No |
| `recording` | `all_supported`, `include_global_resource_types`, `resource_types`. For a limited set, set `all_supported = false` and `include_global_resource_types = false`. | `object({ all_supported = bool, include_global_resource_types = bool, resource_types = list(string) })` | `{ all_supported = true, include_global_resource_types = true, resource_types = [] }` | No |
| `delivery_frequency` | Snapshot delivery frequency: `One_Hour`, `Three_Hours`, `Six_Hours`, `Twelve_Hours` or `TwentyFour_Hours`. | `string` | `"TwentyFour_Hours"` | No |
| `rules` | Managed rules keyed by short name: `identifier`, `description`, `parameters`, `resource_types`. | `map(object({ identifier = string, description = optional(string), parameters = map(string), resource_types = list(string) }))` | `{}` | No |
| `tags` | Caller tags for the role and rules, at most 46. The four mandatory tags win on collision. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `recorder_name` | Configuration recorder name. | No |
| `delivery_channel_name` | Delivery channel name. | No |
| `role_arn` | Recorder role ARN. | No |
| `rule_arns` | Map of rule key to rule ARN. | No |
| `kms_key_arn` | KMS key ARN, read back from the key. | No |
| `bucket_policy_statements` | Bucket policy statements in the `storage/s3/standard` `policy_statements` shape. | No |
