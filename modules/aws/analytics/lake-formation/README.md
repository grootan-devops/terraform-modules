# AWS Lake Formation Module

Governs one Region's Glue Data Catalog with AWS Lake Formation. It sets the data lake
administrators, clears the IAM_ALLOWED_PRINCIPALS default for new databases and tables, registers
S3 locations, writes database, table and data-location grants, and encrypts the Data Catalog with
the caller's KMS key. The module creates no IAM role, no KMS key and no S3 bucket.

Spec: [docs/superpowers/specs/aws/analytics-lake-formation.md](../../../../docs/superpowers/specs/aws/analytics-lake-formation.md).

### Architecture & Managed Resources

| Resource | Count | Purpose |
| --- | --- | --- |
| `aws_lakeformation_data_lake_settings` | 1 | Administrators; empty default permissions for new databases and tables |
| `aws_lakeformation_resource` | `for_each` `locations` | Registered S3 locations |
| `aws_lakeformation_permissions` | `for_each` `database_grants`, `table_grants`, `location_grants` | Grants |
| `aws_glue_data_catalog_encryption_settings` | 1 | SSE-KMS for the catalog and connection passwords |

- The catalog is account and Region scoped. The encryption setting applies to the whole catalog, so
  one stack should own it.
- Owned: the settings, registrations, grants and catalog encryption. Referenced: admin principals,
  registration roles, S3 buckets and the KMS key.
- Lake Formation resources have no tags and no names, so the module has no `tags` input.
- Alarms, backup and log groups do not apply: the module runs no compute and holds no data.
  Catalog changes are recorded by CloudTrail.
- Region: the stack's provider.
- HA: Lake Formation is regional and has no AZ setting.

### Security & Compliance Guardrails

- `kms_key_arn` is required and checked inline: enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, same account. Aliases are rejected.
- Registration roles must trust `lakeformation.amazonaws.com`. A role's S3 policy must grant only the
  read and list actions the location needs.
- Grants are typed and checked at plan time: principal and location ARNs, permission names per grant
  type, grant options as a subset of permissions, `role_arn` XOR `use_service_linked_role`, and a
  location grant must name a location registered by this module.
- Sources: [Lake Formation developer guide](https://docs.aws.amazon.com/lake-formation/latest/dg/what-is-lake-formation.html),
  [Glue Data Catalog encryption](https://docs.aws.amazon.com/glue/latest/dg/encrypt-glue-data-catalog.html),
  [Lake Formation quotas](https://docs.aws.amazon.com/lake-formation/latest/dg/limits.html).

#### Caller's KMS key policy statements

The caller adds these to the key from `security/kms`. Glue reads and writes the catalog with the key:

- Principal `glue.amazonaws.com`, actions `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`,
  `kms:GenerateDataKey*`, `kms:DescribeKey`, condition `aws:SourceAccount` set to the account ID.
- The module's administrators do not need key actions beyond the key-administrator set.

#### Known caveats

- **IAM eventual consistency.** A registration role created in the same apply as the data lake
  settings can fail with an invalid-principal error on the first apply. Re-run `terraform apply`
  after the role exists.
- **Account-wide catalog encryption.** `aws_glue_data_catalog_encryption_settings` replaces any other
  catalog encryption setting in the Region.

## Requirements & Providers

<!-- Generated from versions.tf -->

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (hashicorp/aws) | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

```hcl
module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/lake-formation?ref=<version>"

  application      = "shop"
  environment      = "dev"
  name             = "lake"
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  data_lake_admins = ["arn:aws:iam::111122223333:role/lake-admin"]
}
```

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

## Inputs Specification

<!-- Generated from variables.tf -->

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Rendered label prefix and the `application` part of `name`. | `string` | **Required** | Yes |
| environment | Environment label: dev, staging or prod. | `string` | **Required** | Yes |
| name | Name part of the rendered label. | `string` | **Required** | Yes |
| kms_key_arn | Key ARN that encrypts the Data Catalog. | `string` | **Required** | Yes |
| data_lake_admins | Administrator role or user ARNs (at least one). | `list(string)` | **Required** | Yes |
| locations | S3 locations to register, keyed by stable string. | `map(object({ s3_arn, role_arn, use_service_linked_role }))` | `{}` | No |
| database_grants | Database grants. | `map(object({ principal_arn, database_name, permissions, permissions_with_grant_option }))` | `{}` | No |
| table_grants | Table grants; `table_name` null means all tables. | `map(object({ principal_arn, database_name, table_name, permissions, permissions_with_grant_option }))` | `{}` | No |
| location_grants | Data location grants; default permission `DATA_LOCATION_ACCESS`. | `map(object({ principal_arn, location_arn, permissions, permissions_with_grant_option }))` | `{}` | No |

## Outputs Specification

<!-- Generated from outputs.tf -->

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Catalog ID (account ID). | No |
| arn | Glue Data Catalog ARN. | No |
| name | Rendered label. | No |
| kms_key_arn | Caller's key ARN, read back. | No |
| location_arns | Map of location key to registered S3 ARN. | No |
