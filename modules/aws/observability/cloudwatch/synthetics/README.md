# AWS CloudWatch Synthetics Canary Module

Creates one Amazon CloudWatch Synthetics canary: a scripted probe that runs on a schedule against an
endpoint, writes its artifacts (screenshots, HAR files, logs) to S3 encrypted with a customer managed KMS
key, and reports metrics to CloudWatch. The execution role comes from `security/iam/role`. Validated
against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
caller (stack root: security/kms key, storage/s3 buckets)
  |  application, environment, name, kms_key_arn, artifact_s3_location, code{s3 zip, handler}
  v
observability/cloudwatch/synthetics
  |-- module.execution_role  (security/iam/role)
  |     trust: lambda.amazonaws.com, aws:SourceAccount
  |     inline policy "canary": artifact prefix, script object, cwsyn log group,
  |                              PutMetricData (CloudWatchSynthetics), X-Ray (if tracing), kms on key
  `-- aws_synthetics_canary.this   <application>-<environment>-<name> (<= 21 characters)
        artifact_config.s3_encryption  SSE-KMS, kms_key_arn
        schedule, run_config, retention, start_canary
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_synthetics_canary.this` | Owned | Always created. |
| `module.execution_role` (`security/iam/role`) | Owned child | Always created. |
| `data.aws_kms_key.this` | Read | Inline key check (standard 03 section 3.3). |
| Artifact S3 bucket | Referenced | Caller-owned. The module never creates or policies it. |
| Script S3 object | Referenced | Caller-owned. Read access only, through the role. |
| KMS key and key policy | Referenced | Created by the caller with `security/kms`. |

Alarms are deferred (standard 03 section 3.1), so `alarm_arns` is not exported. Backup is not
applicable: artifacts are kept by canary retention and the caller's bucket (standard 03 section 3.2).
VPC-attached canaries are out of scope in this release.

### Security & Compliance Guardrails

- **Encryption at rest.** Artifacts are always encrypted with `kms_key_arn` (SSE-KMS). The key must be
  enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT` and in the caller's account, checked at
  plan time by postconditions in `data.tf`. Aliases and AWS managed keys are rejected.
- **Key policy (caller responsibility).** The module does not change the key policy. The key policy must
  allow the execution role (its ARN is the output `role_arn`) `kms:Decrypt` and `kms:GenerateDataKey`, and
  the account root must keep administration. If the first apply fails with an invalid-principal error, the
  role did not exist when the key policy referenced it: retry the apply once (standard 05, IAM eventual
  consistency).
- **Least privilege.** The role can write artifacts under the prefix only, read the one script object, write to
  the `cwsyn-<canary>-*` log group, put metrics only in the `CloudWatchSynthetics` namespace, and use X-Ray only
  when `active_tracing = true`.
- **Trust.** Trust is scoped by source account. A source ARN is not used because the canary depends on the role.
- **Environment variables** are not encrypted by a customer key and are visible to anyone who can read the canary.
  Do not put secrets in `environment_variables` (standard 06).
- **Script.** The module does not inspect the script. Pin `code.s3_version` for reproducible runs.
- Reference: [CloudWatch Synthetics canaries](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Synthetics_Canaries.html).

### Quotas

Canaries per account, concurrent runs and run duration are AWS quotas. Check the Synthetics quota page for
your Region; the module does not read quotas at plan time (standard 8.9).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf). Pin the release with `?ref=<version>` (a stable SemVer tag).

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Lowercase label (canary name rules). | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| name | Lowercase component name. | `string` | **Required** | Yes |
| kms_key_arn | Customer managed key ARN or ID for artifacts. | `string` | **Required** | Yes |
| artifact_s3_location | `s3://bucket` or `s3://bucket/prefix`. | `string` | **Required** | Yes |
| code | `{ s3_bucket, s3_key (.zip), s3_version, handler }`. | `object({...})` | **Required** | Yes |
| runtime_version | `syn-...` runtime. | `string` | `syn-nodejs-puppeteer-9.1` | No |
| schedule_expression | `rate(...)` or `cron(...)`. | `string` | `rate(1 hour)` | No |
| memory_in_mb | 960 to 3008, 64 MB steps. | `number` | `960` | No |
| timeout_in_seconds | 1 to 900. | `number` | `300` | No |
| active_tracing | X-Ray tracing. | `bool` | `false` | No |
| environment_variables | Canary environment variables (not secrets). | `map(string)` | `{}` | No |
| success_retention_days | 1 to 455. | `number` | `31` | No |
| failure_retention_days | 1 to 455. | `number` | `31` | No |
| start_canary | Start on apply. | `bool` | `true` | No |
| tags | Additional tags. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Canary name. | No |
| arn | Canary ARN. | No |
| name | Canary name as created. | No |
| role_arn | Execution role ARN. | No |
| kms_key_arn | Artifact key ARN. | No |

[Documentation index](../../../../../docs/README.md)
