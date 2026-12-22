# AWS Glue Module (`analytics/glue`)

Creates the AWS Glue objects a data platform needs around S3 data: Data Catalog databases, crawlers
that infer schema into the catalog, Spark or streaming jobs, and JDBC connections. It sets the
account Data Catalog to SSE-KMS and encrypts crawler and job logs and S3 writes with one
customer managed key. The module creates no KMS key, no IAM role, no bucket and no secret.

### Architecture & Managed Resources

| Resource | Name | Notes |
| --- | --- | --- |
| `aws_glue_catalog_database` | the map key | One per `catalog_databases` key. |
| `aws_glue_data_catalog_encryption_settings` | account singleton | SSE-KMS with `kms_key_arn`; connection passwords encrypted with it. |
| `aws_glue_security_configuration` | `<application>-<environment>-<name>-security` | CloudWatch and S3 encryption with `kms_key_arn`. |
| `aws_glue_crawler` | `<application>-<environment>-<name>-<key>` | One per `crawlers` key, S3 targets. |
| `aws_glue_job` | `<application>-<environment>-<name>-<key>` | One per `jobs` key. |
| `aws_glue_connection` | `<application>-<environment>-<name>-<key>` | One per `connections` key, JDBC only. |

Owned: all of the above. Referenced (caller inputs): the KMS key, the Glue service role, the S3
buckets and prefixes, and the Secrets Manager secrets. Keys use `for_each`, so removing one key
removes one object.

Recovery: Glue holds metadata and code. Data lives in S3 or the source database, which own their
recovery. AWS Backup does not apply.

High availability: Glue is regional and managed. There is no `ha` object.

Alarms: none in v1. A job failure is best caught with an EventBridge rule on Glue job state
changes, which the caller owns.

Quotas to check before a large deployment (Service Quotas, Glue): concurrent job runs, DPUs per
account, and crawlers per account. https://docs.aws.amazon.com/glue/latest/dg/troubleshooting-quotas.html

Security best practices: https://docs.aws.amazon.com/prescriptive-guidance/latest/implementing-security-controls-on-aws/glue.html

Source for the decisions: [Encryption and security configurations](https://docs.aws.amazon.com/glue/latest/dg/encryption-security-configuration.html),
[Data Catalog encryption](https://docs.aws.amazon.com/glue/latest/dg/encrypt-glue-data-catalog.html) and
[JDBC connection properties](https://docs.aws.amazon.com/glue/latest/dg/connection-properties.html).

### Security & Compliance Guardrails

- `kms_key_arn` is required and checked inline: enabled, customer managed, symmetric, encrypt and
  decrypt, and in the caller's account. Aliases are rejected.
- Credentials never enter state. A connection passes the Secrets Manager ARN as `SECRET_ID`.
  Job default arguments whose keys contain `password`, `secret` or `token` are rejected.
- The Data Catalog encryption settings are account-wide. Only one stack per account and Region
  should own them; a second stack would overwrite the first.
- Caller key policy statements (the module does not change the key policy). The key policy must
  allow the service role the actions it uses on the key:
  - `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey` and `kms:DescribeKey` for the Glue service
    role, scoped with `kms:ViaService` to `glue.<region>.amazonaws.com` and `logs.<region>.amazonaws.com`.
  - The Glue service principal (`glue.amazonaws.com`) needs the same actions for catalog encryption,
    scoped with `aws:SourceAccount`.
  - The CloudWatch Logs service principal needs `kms:Encrypt`, `kms:Decrypt`, `kms:GenerateDataKey*`
    and `kms:ReEncrypt*` for the log groups, scoped by encryption context.
- The service role needs `secretsmanager:GetSecretValue` on each connection secret and the
  Glue service policy (`AWSGlueServiceRole` or a narrower equivalent) on the S3 paths it reads.
- Retry in the same apply: if the key policy names the service role created in the same apply, the
  first apply can fail with an invalid-principal error. Create the role first, then apply the key
  policy that names it.

### Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input. Tests are written for Terraform 1.17.3 with
`mock_provider`.

### Usage Examples

Both examples reference the public source with `?ref=<version>`. Replace `<version>` with the release
tag your stack pins (for example `aws/analytics/glue/v1.0.0`).

#### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). It adds a JDBC connection in a private
subnet, a curated database, a batch job with two connections and cron-scheduled crawling.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. Letters, digits, hyphens and underscores. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| `name` | Name part, at most 100 characters rendered. | `string` | **Required** | Yes |
| `kms_key_arn` | KMS key ARN or key ID. Encrypts the catalog, logs and S3 writes. | `string` | **Required** | Yes |
| `service_role_arn` | Glue service role ARN, caller owned. | `string` | **Required** | Yes |
| `catalog_databases` | Database name (key) to description, `location_uri` and `parameters`. | `map(object({...}))` | `{}` | No |
| `crawlers` | Crawler key to `database_name`, `s3_targets`, `schedule`, `table_prefix`, behaviours. | `map(object({...}))` | `{}` | No |
| `jobs` | Job key to `script_location`, `command_name`, `glue_version`, `worker_type`, `number_of_workers`, `timeout_minutes`, `max_retries`, `max_concurrent_runs`, `execution_class`, `default_arguments`, `connections`. | `map(object({...}))` | `{}` | No |
| `connections` | Connection key to `jdbc_url`, `secret_arn`, `description`, `enforce_ssl`, `subnet_id`, `security_group_ids`, `availability_zone`. | `map(object({...}))` | `{}` | No |
| `tags` | Caller tags, at most 46 entries. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `kms_key_arn` | ARN of the key that encrypts the module's resources, read back from the key. | No |
| `database_names` | Catalog database names keyed by database key. | No |
| `security_configuration_name` | Security configuration name. | No |
| `crawler_names` | Crawler names keyed by crawler key. | No |
| `crawler_arns` | Crawler ARNs keyed by crawler key. | No |
| `job_names` | Job names keyed by job key. | No |
| `job_arns` | Job ARNs keyed by job key. | No |
| `connection_names` | Connection names keyed by connection key. | No |
| `connection_arns` | Connection ARNs keyed by connection key. | No |

## Tests

`tests/unit.tftest.hcl` uses `mock_provider` and covers naming, encryption wiring, the absence of
credentials in connections, and negative cases for each cross-input rule.
