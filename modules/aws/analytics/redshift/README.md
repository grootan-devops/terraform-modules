# Amazon Redshift Serverless Module (`analytics/redshift`)

Creates an Amazon Redshift Serverless namespace (databases, users, encryption key, IAM roles and log
exports) and a workgroup (compute, network and endpoint). The namespace is encrypted with one
customer managed key, and so is the admin password that Redshift stores in Secrets Manager. The
module creates no KMS key, role, subnet, security group, snapshot or secret it does not need.

### Architecture & Managed Resources

| Resource | Name | Notes |
| --- | --- | --- |
| `aws_redshiftserverless_namespace` | `<application>-<environment>-<name>` | `kms_key_id` and the managed admin secret use `kms_key_arn`. `manage_admin_password = true`. |
| `aws_redshiftserverless_workgroup` | `<application>-<environment>-<name>` | Compute and network. Private by default. |

Owned: the namespace and the workgroup. Referenced: the KMS key, the IAM roles, and the subnets and
security groups.

Recovery: Redshift Serverless takes automatic recovery points, retained 24 hours by default. The
module creates no snapshots in v1, so longer retention is a gap; the caller can add
`aws_redshiftserverless_snapshot` resources in its own stack. AWS Backup is not used for the
namespace.

High availability: Redshift Serverless spreads compute over the subnets given. Give it three or more
subnets in different Availability Zones (a service requirement). There is no `ha` object.

Alarms: none in v1. Useful caller alarms are on the `ComputeCapacity` and `QueriesRunning` metrics
of the workgroup, plus a budget on RPU hours. Thresholds depend on the workload.

Quotas to check (Service Quotas, Redshift Serverless): RPU capacity per account and Region, and
the number of namespaces and workgroups. https://docs.aws.amazon.com/redshift/latest/mgmt/serverless-capacity.html

Security best practices: https://docs.aws.amazon.com/redshift/latest/mgmt/security-best-practices.html

Source for the decisions: [Redshift Serverless encryption](https://docs.aws.amazon.com/redshift/latest/mgmt/security-serverless.html),
[managed admin password](https://docs.aws.amazon.com/redshift/latest/mgmt/serverless-admin-password.html)
and [namespaces and workgroups](https://docs.aws.amazon.com/redshift/latest/mgmt/serverless-console-workgroups-namespaces.html).

### Security & Compliance Guardrails

- `kms_key_arn` is required and checked inline: enabled, customer managed, symmetric, encrypt and
  decrypt, and in the caller's account. Aliases are rejected.
- No password is an input or an output. Redshift generates it and stores it in Secrets Manager,
  encrypted with `kms_key_arn`. Consumers read the secret in their own stack; this module does not.
- The workgroup is not publicly accessible by default.
- Caller key policy statements (the module does not change the key policy):
  - The Redshift service needs `kms:Encrypt`, `kms:Decrypt`, `kms:GenerateDataKey`,
    `kms:DescribeKey` and `kms:CreateGrant` on the key, scoped with `kms:ViaService` and
    `aws:SourceAccount`.
  - Secrets Manager needs the same key for the managed secret, through `kms:ViaService` for
    `secretsmanager.<region>.amazonaws.com`.
  - Users who read the secret need `kms:Decrypt` on the key through `kms:ViaService`.
- IAM roles listed in `iam_role_arns` are the caller's. Each needs the S3 and KMS actions it uses
  (for COPY and UNLOAD) and must trust `redshift.amazonaws.com` and `redshift-serverless.amazonaws.com`.
- Retry in the same apply: if the key policy names a role created in the same apply, the first apply
  can fail with an invalid-principal error. Create the role first.

### Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input. Tests are written for Terraform 1.17.3 with
`mock_provider`.

### Usage Examples

Both examples reference the public source with `?ref=<version>`. Replace `<version>` with the release
tag your stack pins (for example `aws/analytics/redshift/v1.0.0`).

#### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). It adds a copy role, a larger RPU cap,
a security group and outputs for the endpoint and the managed secret ARN.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name, lowercase, starts with a letter. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| `name` | Name part; rendered name 3 to 64 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | KMS key ARN or key ID for the namespace and the admin secret. | `string` | **Required** | Yes |
| `workgroup` | `base_capacity` (8 to 512 in steps of 8, default 128), `max_capacity`, `subnet_ids` (at least 3), `security_group_ids`, `port` (default 5439), `enhanced_vpc_routing` (default true), `publicly_accessible` (default false). | `object({...})` | **Required** | Yes |
| `admin_username` | Admin user name. Not `rdsdb`. | `string` | `"admin_user"` | No |
| `db_name` | Default database name. | `string` | `"dev"` | No |
| `iam_role_arns` | Role ARNs for COPY, UNLOAD and federated queries. | `list(string)` | `[]` | No |
| `default_iam_role_arn` | Default role, one of `iam_role_arns`. | `string` | `null` | No |
| `log_exports` | Subset of `userlog`, `connectionlog`, `useractivitylog`. | `list(string)` | all three | No |
| `tags` | Caller tags, at most 46 entries. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `kms_key_arn` | ARN of the key that encrypts the namespace and its admin secret. | No |
| `namespace_name` | Namespace name. | No |
| `namespace_arn` | Namespace ARN. | No |
| `admin_password_secret_arn` | ARN of the Redshift-managed admin secret. The value is not exposed. | No |
| `workgroup_name` | Workgroup name. | No |
| `workgroup_arn` | Workgroup ARN. | No |
| `endpoint_address` | Workgroup endpoint address, null until available. | No |
| `endpoint_port` | Workgroup endpoint port. | No |

## Tests

`tests/unit.tftest.hcl` uses `mock_provider` and covers naming, the key on the namespace and its
managed secret, the managed password, log exports, private default workgroup and negative cases
for the key form, role wiring, subnet count, capacity and admin name.
