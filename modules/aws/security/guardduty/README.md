# AWS GuardDuty Module

Enables one Amazon GuardDuty detector in the Region, manages a set of detector features (with
runtime agent options where they apply), and exports findings to a caller-owned S3 bucket encrypted with the
caller's customer managed KMS key. The module writes no bucket policy: it outputs the statements the
findings bucket needs, and `storage/s3/standard` applies them.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0 (spec:
`docs/superpowers/specs/aws/security-guardduty.md`).

### Architecture & Managed Resources

![GuardDuty architecture](docs/architecture.svg)

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_guardduty_detector.this` | Owned | Always created, enabled, with `finding_publishing_frequency`. |
| `aws_guardduty_detector_feature.this` (for each `features` entry) | Owned | Status per feature, plus `additional_configuration` where the feature supports it. |
| `aws_guardduty_publishing_destination.this` | Owned | S3 destination `findings_bucket_arn`, encrypted with `kms_key_arn`. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current` | Read | The inline key check (standard 03 section 3.3) and the detector ARN parts. |
| Findings bucket | Referenced | Created with `storage/s3/standard`. This module sees only its ARN. |
| KMS key and key policy | Referenced | Created with `security/kms`. The module creates no key, alias or grant. |

Deferred: organization admin and member accounts, threat intel and IP sets, filters and trusted entities,
EventBridge routing of findings, and runtime agent deployment on the AWS side.

### Security & Compliance Guardrails

- **Encryption.** The findings export is encrypted with `kms_key_arn`. The key policy must grant the
  GuardDuty service principal `kms:GenerateDataKey` and `kms:Encrypt` on the key, conditioned on
  `aws:SourceArn` set to the detector ARN. The caller writes this statement when it creates the key.
- **Bucket policy.** Two statements, `GuardDutyBucketLocation` and `GuardDutyPutFindings`, both
  conditioned on `aws:SourceAccount` and `aws:SourceArn` (the detector ARN). They are written by `storage/s3/standard`
  through `policy_statements`. Apply them before the destination is created.
- **Ordering.** The detector is created first, then the bucket policy (which names the detector), then the
  destination. The module's bucket statements do not depend on the destination, so there is no cycle.
- **Features.** The defaults enable the five features listed in the `features` input. Every feature
  name is checked against the allowed list at plan time. Runtime agent options are checked against their feature.
  Confirm the full feature list for the account type in the sandbox before relying on a feature that is not
  in the list (spec open point).
- **Costs.** Several features are billed per event or per resource. Review the GuardDuty pricing page before enabling
  runtime monitoring or malware protection in a large account.
- **Logging.** Findings are the log, delivered to the bucket. No CloudWatch log group is created (standard 3.7).
- **Alarms.** None. The detector publishes no CloudWatch metric in the provider's documented set. Route high-severity
  findings through EventBridge in a separate module (deferred).
- **Quotas.** Detectors per account and Region, and features per detector, are listed on the GuardDuty quotas
  page (https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_quotas.html). The module does not check them.
- **Security best practices.** GuardDuty security guidance:
  https://docs.aws.amazon.com/guardduty/latest/ug/guardduty-best-practices.html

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
module "guardduty" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "threat"
  kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  findings_bucket_arn = "arn:aws:s3:::shop-dev-guardduty-findings"
}
```

### Complete Production Example

[examples/complete/main.tf](examples/complete/main.tf). It wires the findings bucket through `storage/s3/standard`,
hourly publishing, and runtime monitoring with agent options.

```hcl
module "findings_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  # ...
  policy_statements = module.guardduty.bucket_policy_statements
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application label, first part of the rendered name. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name part of the rendered name. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID of the customer managed KMS key for the findings export. Aliases are rejected. | `string` | **Required** | Yes |
| `findings_bucket_arn` | ARN of the findings bucket created with `storage/s3/standard`. | `string` | **Required** | Yes |
| `finding_publishing_frequency` | `FIFTEEN_MINUTES`, `ONE_HOUR` or `SIX_HOURS`. | `string` | `"FIFTEEN_MINUTES"` | No |
| `features` | Features keyed by name: `status` (`ENABLED` or `DISABLED`) and `additional_configuration` (map of option to status). | `map(object({ status = string, additional_configuration = map(string) }))` | Five features ENABLED: `S3_DATA_EVENTS`, `EKS_AUDIT_LOGS`, `EBS_MALWARE_PROTECTION`, `RDS_LOGIN_EVENTS`, `LAMBDA_NETWORK_LOGS` | No |
| `tags` | Caller tags, at most 46. The four mandatory tags win on collision. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `detector_id` | GuardDuty detector ID for the Region. | No |
| `account_id` | Account ID of the detector. | No |
| `features` | Map of feature name to status. | No |
| `publishing_destination_id` | ID of the findings export destination. | No |
| `kms_key_arn` | KMS key ARN, read back from the key. | No |
| `bucket_policy_statements` | Bucket policy statements in the `storage/s3/standard` `policy_statements` shape. | No |
