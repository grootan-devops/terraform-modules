# AWS Security Lake Module

Creates one regional Amazon Security Lake data lake encrypted with the caller's customer managed KMS
key, enables the AWS log sources the caller lists, and creates data-access subscribers for named
external accounts. The data lake is the Region's single Security Lake; the module does not manage
organization enrolment.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
AWS log sources (VPC_FLOW, CLOUD_TRAIL, ...)
        |  aws_securitylake_aws_log_source.this (for_each log_sources)
        v
+---------------------------------------------+
| aws_securitylake_data_lake.this             |  encrypted with kms_key_arn
|   S3 bucket, Glue, Lake Formation           |  metastore role: meta_store_manager_role_arn (input)
+---------------------------------------------+
        |  aws_securitylake_subscriber.this (for_each subscribers)
        v
external subscriber accounts (read through the endpoint and RAM share)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_securitylake_data_lake.this` | Owned | Singleton per Region. Optional `expiration_days` lifecycle rule. |
| `aws_securitylake_aws_log_source.this` | Owned | One per key of `log_sources`. |
| `aws_securitylake_subscriber.this` | Owned | One per key of `subscribers`. Each subscriber source must be a key of `log_sources`. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_region.current` | Read | The inline key check (standard 03 section 3.3) and the Region. |
| KMS key and key policy | Referenced | Created by the caller with `security/kms`. The key policy must allow the Security Lake service principal `kms:Decrypt`, `kms:GenerateDataKey` and `kms:DescribeKey`, conditioned on `aws:SourceAccount`. |
| Metastore manager role | Referenced | Created by the caller. It must trust `securitylake.amazonaws.com`. |

Out of scope: custom log sources, subscriber notifications, replication, organization delegated
admin.

### Security & Compliance Guardrails

- **Encryption at rest.** The S3 bucket is encrypted with `kms_key_arn`. No AWS managed key fallback.
  The key must be enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT` and in the
  caller's account (postconditions on `data.aws_kms_key.this`).
- **Least exposure.** Subscribers get only the sources they list, for one account ID each.
- **External IDs.** Subscriber external IDs are shared with the subscriber account. They are not
  credentials, but they are stored in state.
- **Plan-time checks.** Account IDs, the KMS key form, AWS log source names and expiry are checked
  before apply.

### Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | >= 1.17.0 |
| hashicorp/aws | >= 6.75.0 |

### Usage Examples

Examples reference the public Git source with `?ref=<version>`. Replace `<version>` with the release
your stack pins.

#### Minimal Working Example

See [examples/minimal](examples/minimal/main.tf). In short:

```hcl
module "security_lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-lake?ref=<version>"

  application                 = "shop"
  environment                 = "dev"
  kms_key_arn                 = module.kms.arn
  meta_store_manager_role_arn = module.metastore_role.arn
}
```

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

### Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Application name, used in governance tags. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| kms_key_arn | ARN or key ID of the customer managed KMS key. Aliases are rejected. | `string` | **Required** | Yes |
| meta_store_manager_role_arn | IAM role ARN Security Lake uses for the metastore. | `string` | **Required** | Yes |
| expiration_days | Days before data expires. `null` adds no rule. | `number` | `null` | No |
| log_sources | AWS log sources keyed by name: `regions`, optional `accounts` and `source_version`. | `map(object({...}))` | `{}` | No |
| subscribers | Data-access subscribers keyed by name: `account_id`, `external_id`, `sources`, `access_type`, `description`. | `map(object({...}))` | `{}` | No |
| tags | Caller tags, at most 46. | `map(string)` | `{}` | No |

### Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| data_lake_arn | Data lake ARN. | No |
| s3_bucket_arn | S3 bucket ARN. | No |
| kms_key_arn | Key ARN read back from the key. | No |
| log_source_ids | Map of source name to log source ID. | No |
| subscriber_arns | Map of subscriber name to ARN. | No |
| subscriber_endpoints | Map of subscriber name to endpoint. | No |
| subscriber_role_arns | Map of subscriber name to the Security Lake role. | No |
| subscriber_resource_share_arns | Map of subscriber name to RAM share ARN. | No |

### Known caveats

- Quotas (for example, log sources and subscribers per account) are not checked at plan time.
- The AWS log source name list is fixed in `variables.tf`. Add a name there when AWS adds a source.
