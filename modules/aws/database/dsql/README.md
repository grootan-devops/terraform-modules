# AWS Aurora DSQL Cluster Module

Creates one Amazon Aurora DSQL cluster encrypted with the caller's customer managed KMS key, with
deletion protection on by default and a cluster resource policy that, by default, denies
connections that do not come through a VPC. Backup is off by default and native point-in-time
recovery is not available, so a default cluster has no recovery point; `backup.create = true`
backs it up daily with AWS Backup through `storage/backup`. Optional parts: a multi-Region cluster
(two peered clusters plus a witness Region, off by default), a VPC allow list in the resource
policy, and CloudWatch alarms.
Clients authenticate with IAM only; the module outputs the cluster ARN for their `dsql:DbConnect`
policies, the cluster endpoint, and the VPC endpoint service name for their interface endpoint.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_dsql_cluster.this` (`kms_encryption_key` = the caller's key ARN, deletion protection, optional `multi_region_properties.witness_region`) | `dsql.tf` | Always |
| `aws_dsql_cluster_peering.this["this"]` | `peering.tf` | `multi_region` is set and `peer_cluster_arns` has one entry |
| `aws_dsql_cluster_policy.this["this"]` (deny `dsql:DbConnect` and `dsql:DbConnectAdmin` outside a VPC, or outside `allowed_vpc_ids`) | `policy.tf` | `access.public_endpoint_allowed = false` (default) |
| `module.alarms` (`observability/cloudwatch/alarm`), `check.alarm_notifications` | `alarms.tf` | The module call is always present; it creates alarms only when `alarms.create = true` |
| `module.backup[0]` (`storage/backup`): vault `<application>-<environment>-<name>` encrypted with `kms_key_arn` (or the existing `backup.vault_arn`), plan with rule `daily`, selection `dsql` naming the cluster ARN, backup role `<application>-<environment>-<name>-backup` | `backup.tf` | `backup.create = true` (off by default) |
| `data.aws_caller_identity.current`, `data.aws_region.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check, Region preconditions) |

There is no top-level `create`. The cluster is always created. The resource policy is on unless
the caller opts in to public access; backup, peering and alarms have their own switches.

**Owned and referenced resources.** Owned: everything above. Referenced (inputs, never created):
the KMS key (`kms_key_arn`), the peer cluster in the other Region (`peer_cluster_arns`), the VPCs
in `allowed_vpc_ids`, the alarm SNS topic. Not created: a KMS key, key policy, alias or grant; a
VPC or interface VPC endpoint (the module outputs `vpc_endpoint_service_name`); a CDC stream
(`aws_dsql_stream`); IAM roles or policies for clients; the Aurora DSQL service-linked role (AWS
creates it); a log group (Aurora DSQL writes no log group; API activity is in CloudTrail);
point-in-time recovery settings (not exposed by provider 6.75.0); AWS Backup Region settings,
notifications, restore testing and backup alarms (the `storage/backup` child supports them; this
module does not pass them).

**Account-wide and Region-wide settings are not managed**: Aurora DSQL cluster quotas (Service
Quotas), the service-linked role `AWSServiceRoleForAuroraDsql`, and AWS Backup Region settings.

**High availability.** A single-Region cluster is active-active across three Availability Zones
with no AZ setting; there is no `ha` object. The multi-Region control is `multi_region` (two
peered Regions plus a witness Region), off by default because peering needs two coordinated
stacks (see Multi-Region peering procedure).

### Security & Compliance Guardrails

- **Encryption at rest is mandatory.** `kms_encryption_key` is always the ARN of the caller's key
  as read back by the inline key check in `data.tf`. The module never sets `"AWS_OWNED_KMS_KEY"`
  and creates no key. The key check fails the plan when the key is disabled, AWS managed, not
  `SYMMETRIC_DEFAULT`, not `ENCRYPT_DECRYPT`, or in another account. Aurora DSQL supports
  symmetric keys only. Multi-Region (`mrk-`) keys are accepted.
- **No public connections by default.** The cluster policy denies `dsql:DbConnect` and
  `dsql:DbConnectAdmin` when `aws:SourceVpc` is absent (default) or not in `allowed_vpc_ids`.
  `Resource` is `"*"`: in a cluster policy `*` means the cluster that holds the policy, and a
  restore fails if the policy names a specific cluster ARN. The deny covers only the connect
  actions, so cluster management and the policy itself stay manageable by the account. Public
  access is an explicit opt-in (`access.public_endpoint_allowed = true`, which attaches no policy).
  This is a security default (standard 08 section 8.3), not a guardrail: no SCP, RCP or IAM
  deny-ban is created.
- **Authentication.** IAM is the only connection control: a client needs an identity policy that
  allows `dsql:DbConnect` (or `dsql:DbConnectAdmin` for the `admin` role) on `arn`, and generates
  a short-lived token. There are no passwords and no secrets in state.
- **Encryption in transit.** Aurora DSQL encrypts all client traffic with TLS and requires TLS 1.2
  or later; there is no TLS setting to manage.
- **Deletion protection** is on by default. `cluster.force_destroy = true` lets `terraform
  destroy` turn it off first; leave it `false` outside disposable stacks.
- **Same-account only.** Aurora DSQL resource policies cannot grant other accounts.
- **IAM.** The only role is the AWS Backup service role that `storage/backup` creates through
  `security/iam/role` when `backup.create = true` (trust `backup.amazonaws.com`, the AWS managed
  `AWSBackupServiceRolePolicyForBackup`, and an inline policy on `kms_key_arn`; see the
  `storage/backup` README). `permissions_boundary_arn` sets its permissions boundary. No guardrails
  (SCP, RCP or deny statements) are added.
- **Environment is a label.** No default depends on `environment`.

AWS references: [Data encryption](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/data-encryption.html),
[Security best practices](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/best-practices-security.html),
[Resource-based policies](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/resource-based-policies.html),
[Resource-based policy examples](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/rbp-examples.html),
[Block public access](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/rbp-block-public-access.html),
[Authentication and authorization](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/authentication-authorization.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.17.3 (mock-provider unit tests
only; the sandbox test is written, not run). The unit tests use `state_key` in one run and so need
Terraform 1.11 or later; the module itself needs 1.9. The module declares no `provider` block and
no `region` input; the calling stack's provider sets the Region. Child modules (same repository and
release): `observability/cloudwatch/alarm` (`source = "../../observability/cloudwatch/alarm"`) and
`storage/backup` (`source = "../../storage/backup"`, at `modules/aws/storage/backup`), which in
turn calls `security/iam/role` and `observability/cloudwatch/alarm`. A copy of this module must keep
those folders at the same relative paths.

## Usage Examples

### Minimal Working Example

```hcl
module "dsql" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application = "payments"
  environment = "dev"
  name        = "ledger"
  kms_key_arn = module.kms.arn
}
```

Full file: `examples/minimal/main.tf`.

### Complete Production Example

```hcl
module "dsql" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "ledger"
  kms_key_arn = module.kms.arn

  tags = { DataClass = "confidential" }

  cluster = {
    deletion_protection_enabled = true
    force_destroy               = false
  }

  multi_region = {
    witness_region    = "us-west-2"
    peer_cluster_arns = ["arn:aws:dsql:us-east-2:111122223333:cluster/abcde1f234ghijklmnop5qr6st"]
  }

  access = {
    allowed_vpc_ids = ["vpc-0a1b2c3d4e5f60718"]
  }

  backup = {
    create            = true
    retention_days    = 35
    copy_to_vault_arn = "arn:aws:backup:us-east-2:111122223333:backup-vault:payments-prod-ledger"
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
    thresholds    = { total_dpu = 5000 }
  }
}
```

Full file, with the `security/kms` key and its policy statements: `examples/complete/main.tf`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name and the `Application` tag. Tag value characters (`A-Z a-z 0-9`, space, `_ . : / = + @ -`). | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Last part of the rendered name `<application>-<environment>-<name>` (the cluster `Name` tag). Tag value characters; rendered name at most 256 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN or key ID in the caller's account. The cluster receives the key ARN read back by the key check; the backup vault is encrypted with it too. | `string` | **Required** | Yes |
| `permissions_boundary_arn` | IAM policy ARN (20 to 2,048 characters) set as the permissions boundary of the AWS Backup service role. `null` sets none. | `string` | `null` | No |
| `tags` | Additional tags. At most 46 distinct keys counting the 4 governance tags; no `aws:` prefix. Governance tags win. | `map(string)` | `{}` | No |
| `cluster` | `deletion_protection_enabled` (default `true`), `force_destroy` (default `false`). | `object({...})` | `{}` | No |
| `multi_region` | `witness_region` (Region pattern, not the current Region; ForceNew), `peer_cluster_arns` (0 or 1 cluster ARN in a third Region, default `[]`). Null is single-Region. | `object({...})` | `null` | No |
| `access` | `public_endpoint_allowed` (default `false`; `true` attaches no policy), `allowed_vpc_ids` (default `[]`; `vpc-` IDs; not combinable with `public_endpoint_allowed = true`). | `object({...})` | `{}` | No |
| `backup` | `create` (default `false`), `vault` (`"create"` default or `"existing"`), `vault_arn` (only with `"existing"`), `retention_days` (default `35`, whole days >= 1), `schedule` (default `cron(0 5 ? * * *)`, a `cron(...)` expression), `copy_to_vault_arn` (default `null`). With `create = true`, `application` and `name` must be `[A-Za-z0-9_-]` only. See section Backup and recovery. | `object({...})` | `{}` | No |
| `alarms` | `create` (default `false`), `sns_topic_arn`, `disabled`, `thresholds`. Keys in section Alarms. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Cluster identifier (26 characters). | No |
| `arn` | Cluster ARN, for consumer IAM policies. | No |
| `name` | Rendered name `<application>-<environment>-<name>` (the `Name` tag; DSQL clusters have no name argument). | No |
| `kms_key_arn` | The caller's key ARN read back by the key check. Never null. | No |
| `endpoint` | Cluster endpoint `<id>.dsql.<region>.on.aws`, built from the cluster identifier and the provider's Region (the provider exports no endpoint attribute). | No |
| `backup_plan_arn` | ARN of the AWS Backup plan; `null` when `backup.create = false`. | No |
| `backup_vault_arn` | ARN of the backup vault (created or existing); `null` when `backup.create = false`. | No |
| `vpc_endpoint_service_name` | Service name for the interface VPC endpoint clients use. | No |
| `encryption_status` | `encryption_details[0].encryption_status` (for example `ENABLED`, `KMS_KEY_INACCESSIBLE`). | No |
| `peer_cluster_arns` | `multi_region.peer_cluster_arns`; null when `multi_region` is null. | No |
| `alarm_arns` | Map of alarm key to alarm ARN; empty when alarms are off. | No |

Provider 6.75.0 exports no endpoint attribute, so `endpoint` is built in `locals.tf` from the
cluster identifier and `data.aws_region.current`, in the form AWS documents. With the default
resource policy, connections must still arrive through an interface VPC endpoint.

## Caller key policy statements

The module creates no key policy. The caller puts these statements in the key policy when it
creates the key with `security/kms` (standard 03 section 3.3). Replace the Region and account.

| ID | Principal | Actions | Conditions |
| --- | --- | --- | --- |
| KP1 | Service `dsql.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey` | `aws:SourceArn` like `arn:aws:dsql:<region>:<account>:cluster/*`; `kms:EncryptionContext:aws:dsql:ClusterId` like `*` |
| KP1 | Service `dsql.amazonaws.com` | `kms:DescribeKey` | `aws:SourceArn` like `arn:aws:dsql:<region>:<account>:cluster/*` (DescribeKey carries no encryption context, so it sits in its own statement) |
| KP2 | The role that applies this module | The same six actions (`key_user_arns` in `security/kms`) | None beyond the key policy; Aurora DSQL uses the key on behalf of this role at create and key change |
| KP3 | Backup vault (`backup.create`): as listed in the `storage/backup` README, the account root (`kms:*`, always written by `security/kms`) so the backup role's inline key policy takes effect | `kms:CreateGrant` for the principals that run backups | `kms:GrantIsForAWSResource = true`, `kms:ViaService = backup.*.amazonaws.com`, `kms:EncryptionContextKeys = aws:backup:backup-vault`. Do not name the backup role in the key policy (it is created after the key; standard 05) |

The `cluster/*` wildcard is used because the cluster identifier is not known before the cluster
exists. Through `security/kms`, KP1 is one `service_principals` entry with `source_arns`
(rendered `ArnLike aws:SourceArn`), as in `examples/complete`.
`security/kms` writes encryption-context conditions with `StringEquals`, so the `ClusterId` `*`
condition cannot be expressed there; the `aws:SourceArn` scope is the control in that case.

**Multi-Region**: each Region's cluster uses its own key in its own Region, and each key needs
its own KP1 and KP2. **If the key becomes unusable** (disabled, scheduled for deletion, or its
policy loses KP1), clients cannot connect and `encryption_status` becomes `KMS_KEY_INACCESSIBLE`;
restore key access and the cluster recovers. The module cannot read the key policy (no provider
data source returns it), so a missing statement shows up only at apply or later.

## Integration

- **Consumers** (application roles): the caller writes an identity policy with
  `dsql:DbConnect` on `module.dsql.arn` (or `dsql:DbConnectAdmin` for the `admin` database role)
  and attaches it to the role, for example through `security/iam/role`. The module does not write
  or attach consumer policies.
- **Network**: with the default policy, clients connect through an interface VPC endpoint created
  from `vpc_endpoint_service_name` in the client's VPC. With `allowed_vpc_ids`, only those VPCs
  can connect. The module does not create the endpoint.
- **Policy changes** are eventually consistent and take effect within about one minute.

## Multi-Region peering procedure

A multi-Region cluster is two clusters in two Regions plus a witness Region, each cluster managed
by its own stack (its own provider and key). Peering (`aws_dsql_cluster_peering`) is accepted only
while a cluster is `PENDING_SETUP`.

1. In both stacks set `multi_region = { witness_region = "<witness>" }` with the same witness and
   no peers. Apply both. Each cluster is created in `PENDING_SETUP`.
2. Within 30 minutes, set `peer_cluster_arns = [<the other cluster's arn>]` in both stacks and
   apply both concurrently. Peer ARNs must be known at plan (pass the literal ARN or read it from
   the other stack's state), because they select whether the peering resource exists.
3. Both clusters become `ACTIVE`. The witness Region must differ from both cluster Regions; the
   module checks the witness and the peer Region against the current Region at plan.

Risks: a peering that times out (30 minutes) cannot be retried; delete and recreate the clusters.
Changing the peer list or the witness later replaces the peering or the cluster. An unpeered
multi-Region cluster counts against the multi-Region quota (5 per Region) until it is deleted.
Cross-account peering is not checked. Three-Region peer sets are not supported by this module.

## Alarms

Off by default. `alarms.create = true` creates every key except those in `alarms.disabled`.
Namespace `AWS/AuroraDSQL`, dimension `ClusterId = id`, `treat_missing_data = notBreaching`, one
evaluation period with one datapoint. Thresholds are owner defaults, not AWS values.

| Key | Metric | Statistic / period | Default threshold | Action when it fires |
| --- | --- | --- | --- | --- |
| `occ_conflicts` | `OccConflicts` | Sum, 300 s | > 100 | Check client retries on SQLSTATE 40001, shorten transactions, spread hot keys |
| `query_timeouts` | `QueryTimeouts` | Sum, 300 s | >= 1 | Find slow statements (300 s transaction limit), add indexes, split transactions |
| `total_dpu` | `TotalDPU` | Sum, 3600 s | > 13699 | Cost alarm; check ReadDPU, WriteDPU, ComputeDPU for the workload that grew |
| `connection_count` | `ClusterConnectionCount` | Maximum, 300 s | > 8000 | Near the 10,000-connection quota; check leaks, pool connections, request an increase |

Renaming a key is a breaking change (the alarm is recreated). A `check` warns when alarms are on
without `sns_topic_arn`. Source: [Monitoring with CloudWatch](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/cloudwatch-monitoring.html).

## Backup and recovery

**A default cluster has no backup.** Native point-in-time recovery is off by default and cannot be
turned on in provider 6.75.0 (`aws_dsql_cluster` has no PITR argument), and `backup.create`
defaults to `false`. So a cluster created with the defaults has no recovery point of any kind; it
can be restored only from AWS Backup, and only if `backup.create = true` was set before the data
was lost. Set `backup.create = true` for any cluster whose data must survive deletion or
corruption.

AWS Backup supports Aurora DSQL, so the module backs the cluster up through the child module
`storage/backup` (`source = "../../storage/backup"`; standard 03 section 3.2) when
`backup.create = true`. With `create = false` (the default) the module creates no backup resources
and `backup_plan_arn` and `backup_vault_arn` are `null`.

- **Vault.** `backup.vault = "create"` (default) creates the vault `<application>-<environment>-<name>`
  encrypted with `kms_key_arn`; `"existing"` uses `backup.vault_arn` (same account and Region,
  already encrypted with `kms_key_arn`; `storage/backup` checks both at plan). AWS Backup fully
  manages Aurora DSQL, so recovery points are encrypted with the vault key, independent of the
  cluster key.
- **Plan and selection.** One rule `daily` at `backup.schedule` (default `cron(0 5 ? * * *)` UTC)
  keeps recovery points `backup.retention_days` (default 35). The one selection `dsql` names this
  cluster by ARN; AWS assigns the identifier, so the ARN is known once the cluster exists. Because
  the resource is named explicitly, the AWS Backup service opt-in setting does not apply (it is
  required only for Aurora, Neptune and DocumentDB).
- **Backup role.** `storage/backup` creates `<application>-<environment>-<name>-backup` with
  `AWSBackupServiceRolePolicyForBackup` and an inline policy on `kms_key_arn`;
  `permissions_boundary_arn` sets its boundary.
- **Names.** The vault and plan names allow only `[A-Za-z0-9_-]`, so with `backup.create = true`
  `application` and `name` are checked against that set at plan (the cluster itself accepts any tag
  value character). Above 50 characters `storage/backup` truncates the names with a hash.
- **Cross-Region copy.** `backup.copy_to_vault_arn` copies each recovery point to another vault,
  off by default. A multi-Region restore needs an identical copy of the recovery point in each peer
  Region, so for a multi-Region cluster point it at a vault in the peer Region (each Region's stack
  backs up its own cluster). AWS Backup cannot restore three-Region clusters.
- **Restore procedure** (only with `backup.create = true` and at least one recovery point). A
  restore from an AWS Backup recovery point always creates a new cluster with a new identifier
  and ARN. In AWS Backup, pick the recovery point and
  set the cluster encryption key to this key (otherwise the restore uses the default AWS key) and
  deletion protection on. Import the new cluster into a stack that uses this module, or create it with this
  module and point clients at the new ARN, endpoint and endpoint service. The cluster policy uses
  `Resource = "*"`, so it is valid on the restored cluster. Schedule a restore test manually: AWS
  Backup restore testing does not support Aurora DSQL.
- **Default.** Backup is off (`backup.create = false`); that suits disposable clusters only.
  Production clusters must set `backup.create = true`.
- Backup job alarms and notifications belong to `storage/backup`; this module does not pass them.
  A vault with recovery points cannot be destroyed until they are deleted.

Other recovery controls: deletion protection (default on), `force_destroy` (default off), and, for
multi-Region clusters, the second Region. Sources:
[Backup and restore for Aurora DSQL](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/backup-aurora-dsql.html),
[Using AWS Backup with Aurora DSQL](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/aws-backup.html),
[Aurora DSQL restore](https://docs.aws.amazon.com/aws-backup/latest/devguide/restore-auroradsql.html),
[Feature availability by resource](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html),
[Service opt-in](https://docs.aws.amazon.com/aws-backup/latest/devguide/getting-started.html).

## Validation placement and spec deviations

Plan-time checks (standard 08 section 8.9), each with a negative test in `tests/unit.tftest.hcl`:
`application` and `name` characters, rendered name at most 256, `environment`, `tags` at most 46
distinct keys with the governance tags and no `aws:` key prefix,
`kms_key_arn` form (no alias), the five key postconditions, `permissions_boundary_arn` form,
`backup` (vault mode and `vault_arn` pairing, whole `retention_days` >= 1, `cron(...)` schedule,
vault and copy ARN form, `application` and `name` in `[A-Za-z0-9_-]` when `backup.create = true`), `witness_region` pattern, peer ARN
pattern (`cluster/` plus a 26-character `a-z0-9` identifier), at most one peer, `allowed_vpc_ids`
pattern, `public_endpoint_allowed` with `allowed_vpc_ids`, unknown alarm keys, `sns_topic_arn`
pattern; preconditions on the cluster (witness not the current Region) and on the peering (peer
Region not the current Region and not the witness Region).

Deviations from the discovery spec:

- The witness-versus-current-Region precondition sits on `aws_dsql_cluster.this` (`dsql.tf`), not
  in `peering.tf`, so it also catches a multi-Region cluster created without peers (the peering
  resource does not exist then).
- The policy JSON is built with `jsonencode` in `locals.tf` instead of `aws_iam_policy_document`
  in `data.tf`, so the unit tests can assert the statement (a mocked data source returns no real
  JSON). Standard 08 section 8.8 allows policy JSON in locals.
- KP1 lists `kms:DescribeKey` in its own statement without the encryption-context condition, as
  in the AWS example; DescribeKey carries no encryption context.
- Backup is off by default (`backup.create = false`). Standard 03 section 3.2 asks for an AWS
  Backup plan and vault when AWS Backup supports the resource type, which it does for Aurora DSQL.
  The default follows the module owner's decision (off), under a standard 03 section 3.2 waiver.
  A default cluster therefore has no recovery point; production clusters must set
  `backup.create = true` (see Backup and recovery).

## Known caveats and recreation risks

- Changing `multi_region.witness_region`, or moving between single-Region and multi-Region,
  replaces the cluster. The data is lost unless `backup.create = true` left a recovery point to
  restore from. Deletion protection blocks the destroy, so the apply fails safely until protection
  is lifted.
- Changing `peer_cluster_arns` after peering replaces the peering resource, which AWS rejects
  outside `PENDING_SETUP`.
- With the default policy, clients outside a VPC cannot connect; create the interface endpoint
  first.
- Changing `application`, `environment` or `name` only retags the cluster (it has no name), but
  with `backup.create = true` it replaces the backup vault, plan, selection and role (they are
  named after it). A vault that
  holds recovery points cannot be destroyed, so that apply fails until they are deleted or
  `backup.vault = "existing"` keeps the old vault.
- With `backup.create = true` and `backup.vault = "create"`, changing `kms_key_arn` replaces the
  backup vault (a vault's key cannot change).

## Quotas and limits

From [Cluster quotas and database limits](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/CHAP_quotas.html):
20 single-Region and 5 multi-Region clusters per account per Region; 10,000 connections per
cluster, 100 new connections per second (burst 1,000); 300-second maximum transaction time;
3,000 rows and 10 MiB modified per transaction. Quotas are not checked at plan time.
