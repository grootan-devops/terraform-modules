# AWS CloudTrail Module

Creates one Amazon CloudTrail trail, named `<application>-<environment>-<name>`, that records
management events from every Region into a log bucket, encrypted with the caller's customer managed KMS
key. Optional S3 object and Lambda data events are added through the event selector. The module
writes no bucket policy: it outputs the statements the log bucket needs, and `storage/s3/standard` applies them.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0 (spec:
`docs/superpowers/specs/aws/security-cloudtrail.md`).

### Architecture & Managed Resources

![CloudTrail architecture](docs/architecture.svg)

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_cloudtrail.this` | Owned | Always created. Multi-Region, log file validation on, one event selector. |
| `data.aws_kms_key.this` | Read | Inline key check (standard 03 section 3.3). |
| `data.aws_caller_identity`, `data.aws_partition`, `data.aws_region` | Read | Build the trail ARN for the bucket statements. |
| Log bucket | Referenced | Created with `storage/s3/standard`. This module sees only its name. |
| KMS key and key policy | Referenced | Created with `security/kms`. The module creates no key, alias or grant. |

No CloudWatch Logs delivery, no metric-filter alarms and no SNS topic. These are deferred: they need a log
group and a delivery role, and are the next iteration. There are no alarms, because CloudTrail publishes no
CloudWatch metric; standard 3.7 logging is the trail itself.

Deferred: organization trails (need the management account), insight and advanced event selectors.

### Security & Compliance Guardrails

- **Encryption.** Log files are encrypted with `kms_key_arn`. The key policy must grant
  `cloudtrail.amazonaws.com` `kms:GenerateDataKey*` and `kms:DescribeKey`, with
  `kms:EncryptionContext:aws:cloudtrail:arn` set to the trail ARN `arn:<partition>:cloudtrail:<region>:<account>:trail/<name>`.
  The caller writes this statement when it creates the key.
- **Integrity.** `enable_log_file_validation` defaults to `true`.
- **Bucket policy.** Two statements, `CloudTrailAclCheck` (`s3:GetBucketAcl`) and `CloudTrailWrite`
  (`s3:PutObject` under `AWSLogs/<account>/`, `bucket-owner-full-control`), both conditioned on
  `aws:SourceArn`. The bucket policy is written by `storage/s3/standard` through `policy_statements`.
- **Coverage.** Multi-Region by default, global service events on by default.
- **Data events.** Off by default. They are billed per event; enable them only for buckets and functions that
  need object-level audit.
- **Ordering.** The bucket and its policy must exist before the trail is created. The trail ARN in the
  policy is built from the name, so the bucket can be planned first without a cycle.
- **Account limits.** Trails per account and per Region are listed in the AWS CloudTrail quotas page
  (https://docs.aws.amazon.com/awscloudtrail/latest/userguide/cloudtrail-quotas.html). The module does not check them.
- **Security best practices.** CloudTrail security best practices:
  https://docs.aws.amazon.com/awscloudtrail/latest/userguide/best-practices-security.html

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
module "audit_trail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cloudtrail?ref=<version>"

  application    = "shop"
  environment    = "dev"
  name           = "audit"
  kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  s3_bucket_name = "shop-dev-cloudtrail-logs"
}
```

### Complete Production Example

[examples/complete/main.tf](examples/complete/main.tf). It wires the bucket through `storage/s3/standard` and
adds S3 and Lambda data events.

```hcl
module "log_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  # ...
  policy_statements = module.audit_trail.bucket_policy_statements
}
```

Set `s3_bucket_name` to the bucket's name literally, as the example does. Passing `module.log_bucket.name`
would create a cycle, because the bucket policy depends on the trail module's outputs.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application name, first part of the trail name and the Application tag. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Trail name part. The rendered name must be 3 to 128 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID of the customer managed KMS key for the log files. Aliases are rejected. | `string` | **Required** | Yes |
| `s3_bucket_name` | Name of the log bucket created with `storage/s3/standard`. | `string` | **Required** | Yes |
| `s3_key_prefix` | Optional prefix inside the bucket. No leading or trailing slash. | `string` | `null` | No |
| `multi_region` | Record events from every Region. | `bool` | `true` | No |
| `include_global_service_events` | Record global service events such as IAM and STS. | `bool` | `true` | No |
| `enable_log_file_validation` | Write digest files for integrity checks. | `bool` | `true` | No |
| `read_write_type` | Management event selector: `All`, `ReadOnly` or `WriteOnly`. | `string` | `"All"` | No |
| `data_events` | `s3_object_bucket_arns` (list, `arn:<partition>:s3:::<bucket>/`) and `lambda_function_arns` (list of function ARNs). | `object({ s3_object_bucket_arns = list(string), lambda_function_arns = list(string) })` | `{}` | No |
| `tags` | Caller tags, at most 46. The four mandatory tags win on collision. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `arn` | Trail ARN. | No |
| `name` | Trail name. | No |
| `home_region` | Home Region of the trail. | No |
| `kms_key_arn` | KMS key ARN, read back from the key. | No |
| `bucket_policy_statements` | Bucket policy statements in the `storage/s3/standard` `policy_statements` shape. | No |
