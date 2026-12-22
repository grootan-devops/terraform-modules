# Amazon Athena Module (`analytics/athena`)

Creates an Amazon Athena workgroup for interactive SQL over S3 data, with query results and customer
content encrypted by one customer managed key, and registers data catalogs for the workgroup to use
(the Glue Data Catalog of an account, or a Lambda federated connector). The module creates no KMS key,
no bucket, no Lambda function and no Glue database.

### Architecture & Managed Resources

| Resource | Name | Notes |
| --- | --- | --- |
| `aws_athena_workgroup` | `<application>-<environment>-<name>` | SSE-KMS results, customer content encrypted with `kms_key_arn`, enforced configuration. |
| `aws_athena_data_catalog` | the map key | One per `data_catalogs` key. GLUE or LAMBDA. |

Owned: the workgroup and the data catalogs. Referenced: the KMS key, the results bucket, the Glue
catalog (by account ID) and the Lambda connector (by function ARN).

Recovery: Athena holds no data. Query history is kept in the workgroup and encrypted with the same
key. Results are objects in the caller's bucket. AWS Backup does not apply.

High availability: Athena is serverless and regional. There is no `ha` object.

Alarms: none in v1. The workgroup publishes metrics when `publish_cloudwatch_metrics` is true
(default). Useful caller alarms are `ProcessedBytes` and `QueryQueueTime` on the workgroup dimension,
set by the caller where the thresholds are known. The `bytes_scanned_cutoff_per_query` limit cancels
runaway queries.

Quotas to check (Service Quotas, Athena): concurrent DML queries per account and the active
workgroups per account. https://docs.aws.amazon.com/athena/latest/ug/service-limits.html

Security best practices: https://docs.aws.amazon.com/athena/latest/ug/security-best-practices.html

Source for the decisions: [Athena encryption](https://docs.aws.amazon.com/athena/latest/ug/encryption.html),
[workgroup settings](https://docs.aws.amazon.com/athena/latest/ug/workgroups-create-update-delete.html)
and [data catalogs](https://docs.aws.amazon.com/athena/latest/ug/connect-to-a-data-source.html).

### Security & Compliance Guardrails

- `kms_key_arn` is required and checked inline: enabled, customer managed, symmetric, encrypt and
  decrypt, and in the caller's account. Aliases are rejected.
- The workgroup enforces its configuration by default, so a client cannot write results to another
  bucket or disable encryption.
- Caller key policy statements (the module does not change the key policy):
  - Users and roles that run queries need `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey` and
    `kms:DescribeKey` on the key, through `kms:ViaService` for `athena.<region>.amazonaws.com` and
    `s3.<region>.amazonaws.com`.
  - Results bucket: encrypted with the same key, with the bucket policy allowing the query role.
- Data catalog hooks: a LAMBDA catalog needs the connector's execution role to read the source
  store. The module does not grant it.
- The workgroup has no IAM role argument. Clients need `athena:StartQueryExecution` on
  `workgroup_arn` in their own IAM policies.

### Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input. Tests are written for Terraform 1.17.3 with
`mock_provider`.

### Usage Examples

Both examples reference the public source with `?ref=<version>`. Replace `<version>` with the release
tag your stack pins (for example `aws/analytics/athena/v1.0.0`).

#### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). It adds the account Glue catalog, a
federated Lambda connector and a scan cutoff.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| `name` | Name part, workgroup name at most 128 characters rendered. | `string` | **Required** | Yes |
| `kms_key_arn` | KMS key ARN or key ID for results and customer content. | `string` | **Required** | Yes |
| `output_location` | `s3://` URI for query results, ending in `/`. | `string` | **Required** | Yes |
| `description` | Workgroup description. | `string` | `null` | No |
| `state` | `ENABLED` or `DISABLED`. | `string` | `"ENABLED"` | No |
| `force_destroy` | Delete query history when the workgroup is destroyed. | `bool` | `false` | No |
| `expected_bucket_owner` | 12-digit account that owns the results bucket. | `string` | `null` | No |
| `enforce_workgroup_configuration` | Clients cannot override workgroup settings. | `bool` | `true` | No |
| `publish_cloudwatch_metrics` | Publish query metrics to CloudWatch. | `bool` | `true` | No |
| `bytes_scanned_cutoff_per_query` | Cancel a query after this many bytes (10 MB to 1 TB). | `number` | `10737418240` | No |
| `requester_pays_enabled` | Requesters pay S3 transfer costs. | `bool` | `false` | No |
| `engine_version` | Athena engine version. | `string` | `"Athena engine version 3"` | No |
| `data_catalogs` | Catalog name to `type` (GLUE or LAMBDA), `description`, `catalog_id` (GLUE) or `lambda_arn` (LAMBDA). | `map(object({...}))` | `{}` | No |
| `tags` | Caller tags, at most 46 entries. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `kms_key_arn` | ARN of the key that encrypts results and customer content. | No |
| `workgroup_name` | Workgroup name. | No |
| `workgroup_arn` | Workgroup ARN, for IAM policies. | No |
| `data_catalog_names` | Data catalog names keyed by catalog name. | No |
| `data_catalog_arns` | Data catalog ARNs keyed by catalog name. | No |

## Tests

`tests/unit.tftest.hcl` uses `mock_provider` and covers naming, SSE-KMS wiring, enforced
configuration, catalog parameters and negative cases for the key form and catalog rules.
