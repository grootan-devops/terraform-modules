# Amazon Macie Module

Enables Amazon Macie in the Region for the account, exports classification findings to a caller-owned S3
bucket encrypted with the caller's customer managed KMS key, and creates any number of classification jobs
(one-time or scheduled) on named buckets. The module writes no bucket policy: it outputs the statements the
findings bucket needs, and `storage/s3/standard` applies them.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0 (spec:
`docs/superpowers/specs/aws/security-macie.md`).

### Architecture & Managed Resources

![Macie architecture](docs/architecture.svg)

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_macie2_account.this` | Owned | Always created, status `ENABLED`, with `finding_publishing_frequency`. |
| `aws_macie2_classification_export_configuration.this` | Owned | Always created. Export to `findings_bucket_arn` under `findings_key_prefix`, encrypted with `kms_key_arn`. |
| `aws_macie2_classification_job.this` (for each `classification_jobs` entry) | Owned | Named `<application>-<environment>-<name>-<key>`. Created after the account. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current` | Read | The inline key check (standard 03 section 3.3) and the account ID. |
| Findings bucket | Referenced | Created with `storage/s3/standard`. This module sees only its ARN and derives the name from it. |
| KMS key and key policy | Referenced | Created with `security/kms`. The module creates no key, alias or grant. |

Deferred: organization admin and member accounts, findings filters and suppression rules, custom data
identifiers, and sensitive data discovery reports.

### Security & Compliance Guardrails

- **Encryption.** The classification export is encrypted with `kms_key_arn`. The key policy must allow the
  Macie service principal `kms:GenerateDataKey` and `kms:Encrypt` on the key, conditioned on
  `aws:SourceAccount`. The caller writes this statement when it creates the key.
- **Scanned buckets.** Classification reads the scanned buckets through the Macie service-linked role. If a
  scanned bucket is encrypted with a customer managed key, that key's policy must also let the Macie role decrypt.
  The module does not change scanned buckets or their keys.
- **Bucket policy.** Two statements, `MacieBucketLocation` and `MaciePutFindings`, both conditioned on
  `aws:SourceAccount`. They are written by `storage/s3/standard` through `policy_statements`. Apply them before the export
  configuration is created.
- **Cost.** Classification jobs are billed per object and per byte scanned. Sampling (`sampling_percentage`)
  reduces the cost. A ONE_TIME job runs as soon as it is created, so review the bucket list before the first apply.
- **Job names.** A job cannot be renamed, and changing `job_type` replaces the job. Plan a replacement before changing either.
- **Logging.** Classification findings are the log, delivered to the bucket. No CloudWatch log group is created (standard 3.7).
- **Alarms.** None. Macie publishes no CloudWatch metric in the provider's documented set. Job status is read
  through `job_ids` and the Macie console or API.
- **Quotas.** Classification jobs per account and Region are listed on the Macie quotas page
  (https://docs.aws.amazon.com/macie/latest/user/macie-quotas.html). The module does not check them.
- **Security best practices.** Macie security guidance:
  https://docs.aws.amazon.com/macie/latest/user/data-protection-best-practices.html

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
module "macie" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/macie?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "sensitive"
  kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  findings_bucket_arn = "arn:aws:s3:::shop-dev-macie-findings"
}
```

### Complete Production Example

[examples/complete/main.tf](examples/complete/main.tf). It wires the findings bucket through `storage/s3/standard`, hourly
publishing, one monthly scheduled job and one sampled one-time job.

```hcl
module "findings_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  # ...
  policy_statements = module.macie.bucket_policy_statements
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application label, first part of the job names. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name part of the job names. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID of the customer managed KMS key for the export. Aliases are rejected. | `string` | **Required** | Yes |
| `findings_bucket_arn` | ARN of the findings bucket created with `storage/s3/standard`. No object path. | `string` | **Required** | Yes |
| `findings_key_prefix` | Key prefix for the export. No leading or trailing slash. | `string` | `"macie-findings"` | No |
| `finding_publishing_frequency` | `FIFTEEN_MINUTES`, `ONE_HOUR` or `SIX_HOURS`. | `string` | `"FIFTEEN_MINUTES"` | No |
| `classification_jobs` | Jobs keyed by name: `job_type` (`ONE_TIME` or `SCHEDULED`), `account_id`, `bucket_names`, `sampling_percentage` (1 to 100), `description`, `schedule` (`frequency` DAILY, WEEKLY or MONTHLY; `weekly_day`; `monthly_day`). `schedule` is required for SCHEDULED and forbidden for ONE_TIME. | `map(object({ job_type = string, account_id = string, bucket_names = list(string), sampling_percentage = number, description = optional(string), schedule = optional(object({ frequency = string, weekly_day = string, monthly_day = number })) }))` | `{}` | No |
| `tags` | Caller tags for jobs, at most 46. The four mandatory tags win on collision. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `account_status` | Macie account status. | No |
| `export_bucket_name` | Bucket the findings export writes to. | No |
| `job_ids` | Map of job key to job ID. | No |
| `kms_key_arn` | KMS key ARN, read back from the key. | No |
| `bucket_policy_statements` | Bucket policy statements in the `storage/s3/standard` `policy_statements` shape. | No |
