# AWS EKS Cluster Module

Creates an Amazon EKS control plane: the cluster with envelope encryption under the caller's
customer managed KMS key, its IAM role, the encrypted control-plane log group, an additional
control-plane security group with TCP 443 ingress rules, access entries with access policy
associations, AWS Backup of the cluster through `storage/backup`, and optional CloudWatch alarms.
Node groups, Fargate profiles and add-ons are separate
sibling modules (`compute/eks/node_group`, `compute/eks/fargate_profile`, `compute/eks/addon`).

### Architecture & Managed Resources

```text
caller stack
  security/kms key (kms_key_arn) ----------------------------------------+
  VPC, subnets, extra security groups (network)                          |
                                                                         v
  compute/eks/cluster
    module.cluster_role (security/iam/role)   eks.amazonaws.com, AmazonEKSClusterPolicy
    module.log_group (cloudwatch/log-group)   /aws/eks/<cluster>/cluster, KMS-encrypted
    aws_security_group.this                   extra control-plane group, no egress rules
    aws_vpc_security_group_ingress_rule.api   TCP 443 per api_ingress key
    aws_eks_cluster.this                      API auth mode, secrets encryption, STANDARD support
    terraform_data.kms_key                    replaces the cluster when kms_key_arn changes
    aws_eks_access_entry.this                 per access.entries key
    aws_eks_access_policy_association.this    per entry policy key (<entry>/<policy>)
    module.backup (storage/backup)            vault (kms_key_arn), daily plan, selection "eks" by cluster ARN
    module.alarms (cloudwatch/alarm)          AWS/EKS alarms, off by default
```

| Resource | Owned or referenced | Created when |
| --- | --- | --- |
| `aws_eks_cluster` | Owned | Always |
| Cluster IAM role (child `security/iam/role`) | Owned | Always |
| Control-plane log group (child `observability/cloudwatch/log-group`) | Owned | `logging.types` is not empty (default: all five) |
| `aws_security_group`, `aws_vpc_security_group_ingress_rule` | Owned | `security_group.create` (default true); one rule per `api_ingress` key |
| `aws_eks_access_entry`, `aws_eks_access_policy_association` | Owned | One per `access.entries` key and per entry policy |
| `terraform_data.kms_key` | Owned | Always (replacement trigger, no AWS object) |
| Backup vault, plan, selection `eks` and backup role (child `storage/backup`) | Owned (vault referenced when `backup.vault = "existing"`) | `backup.create = true` (default) |
| CloudWatch alarms (child `observability/cloudwatch/alarm`) | Owned | `alarms.create = true` |
| KMS key, VPC, subnets, extra security groups, IAM principals of access entries | Referenced | Inputs; the module never creates or changes them |
| EKS-created cluster security group | Referenced (output only) | EKS creates it; the module never adds rules to it |
| Node groups, Fargate profiles, add-ons, OIDC provider, Kubernetes objects | Not in scope | Sibling modules, `security/iam/identity-provider`, or Kubernetes tooling |

Ordering: the cluster depends on the role module (so `AmazonEKSClusterPolicy` is attached before
create and detached after delete) and on the log group (otherwise EKS creates an unencrypted group
itself). Add-ons run after node groups; put `depends_on` at the call site.

Out of scope, with the reason: EKS Auto Mode (the module cannot enforce the CMK on storage it creates),
Outposts and hybrid nodes (`outpost_config` conflicts with `encryption_config`), identity provider
configuration, capabilities and Pod Identity associations (not requested), and every account-wide or
Region-wide setting.

### Security & Compliance Guardrails

- **Encryption at rest.** `kms_key_arn` is required (ARN form only, no alias or key ID) and checked
  inline in `data.tf`: enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account,
  and same Region and partition as the cluster. The module creates no key, key policy, alias or grant.
  The key encrypts all Kubernetes API data (on Kubernetes 1.28 and later EKS envelope-encrypts all API
  data, not only Secrets; `resources = ["secrets"]` is fixed and no longer limits the scope) and the
  control-plane log group. Encryption cannot be turned off once on.
- **Key replacement.** The provider silently ignores a changed key on an existing cluster. The module
  ties the cluster to `terraform_data.kms_key`, so a new `kms_key_arn` plans a cluster replacement.
  With deletion protection on, that replacement fails until you set
  `protection.deletion_protection = false` and apply. Rotation of the same key needs nothing.
- **Authentication.** `authentication_mode = "API"` is fixed; access entries are the only access path
  and there is no `aws-auth` ConfigMap. API mode cannot go back to ConfigMap mode.
- **Lock-out guard.** `bootstrap_cluster_creator_admin` defaults to false and cannot be changed
  after create. With it false, at least one STANDARD entry must hold `AmazonEKSClusterAdminPolicy` with
  cluster scope. Recovery: an IAM principal with `eks:CreateAccessEntry` and
  `eks:AssociateAccessPolicy` adds an entry.
- **Endpoint exposure.** Private endpoint only by default. Public access is an opt-in that needs
  explicit CIDRs; `0.0.0.0/0` and `::/0` also need `endpoint.allow_any_cidr = true`.
- **Network.** The module's security group has no egress rules and only TCP 443 ingress rules you
  list; egress comes from the EKS-managed cluster security group. Control-plane egress mode is fixed
  to `AWS_MANAGED`.
- **IAM.** The cluster role trusts `eks.amazonaws.com` and has the AWS managed
  `AmazonEKSClusterPolicy`, which contains `Resource: "*"` statements that EKS requires (AWS API
  requirement, standard 03 section 3.4). `permissions_boundary_arn` is applied to the role.
- **Secrets.** `certificate_authority_data` is public. The module reads no token and outputs nothing
  sensitive. Do not put secrets in tags or access entry fields.
- **Logging.** All five control-plane log types are on by default, retained 90 days.
- AWS best practices: <https://docs.aws.amazon.com/eks/latest/best-practices/security.html>.

#### Owner rules applied (no extended support, no premium tiers)

| Setting | Value | Exposed |
| --- | --- | --- |
| `upgrade_policy.support_type` | `STANDARD` | No. Extended support is not available; EKS upgrades the cluster at the end of standard support |
| `control_plane_scaling_config.tier` | `standard` | No. Provisioned tiers are not available, so the HPA sync period (provisioned only) is not an input |
| `vpc_config.control_plane_egress_mode` | `AWS_MANAGED` | No |
| `kubernetes.version` | Must be in EKS standard support | Checked at plan time with `aws_eks_cluster_versions` |

When the configured version leaves standard support, EKS upgrades the cluster and the plan fails
with the version check until you raise `kubernetes.version` to a standard-support version.

#### Caller key policy statements

The caller adds these statements when it creates the key with `security/kms`. The module changes no
key policy and cannot read one, so a missing statement shows up only at apply or at run time
(log delivery stops, or cluster create fails).

| # | For | Principal | Actions | Condition |
| --- | --- | --- | --- | --- |
| K1 | Control-plane log group | Service `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:Describe*` | `ArnEquals` `kms:EncryptionContext:aws:logs:arn` = `arn:<partition>:logs:<region>:<account>:log-group:/aws/eks/<cluster>/cluster` (no trailing `:*`) |
| K2 | Control-plane log writer | Role `arn:<partition>:iam::<account>:role/aws-service-role/eks.amazonaws.com/AWSServiceRoleForAmazonEKS` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey` | `kms:ViaService` = `logs.<region>.amazonaws.com`. Inferred, not documented (O5); confirm in the sandbox |
| K3 | Cluster create (deployer) | The IAM principal that runs Terraform | `kms:DescribeKey`, `kms:CreateGrant` | None. Do not add `kms:GrantIsForAWSResource`: EKS CreateCluster does not support it (EKS KMS page) |
| K4 | Cluster secrets | None documented | None | Whether the control plane needs more than the grant EKS creates is not documented (O4); nothing is added |
| K5 | Backup vault (`backup.create`) | As listed in the `storage/backup` README (account root `kms:*`; `kms:CreateGrant` for the principals that run backups) | `kms:CreateGrant` | `kms:GrantIsForAWSResource = true`, `kms:ViaService = backup.*.amazonaws.com`, `kms:EncryptionContextKeys = aws:backup:backup-vault`. The cluster-state child recovery point is encrypted with the vault key; persistent-volume recovery points keep the key of each volume |

Retry: the EKS service-linked role may not exist on the first apply in a new account. If a key policy
statement names it before it exists, the key apply fails with an invalid-principal error; create the
cluster first or retry the apply (standard 05).

#### Backup and recovery

AWS Backup supports Amazon EKS
(<https://docs.aws.amazon.com/aws-backup/latest/devguide/eks-backups.html>), and EKS has no native
point-in-time recovery, so the module backs the cluster up through `storage/backup` (standard 03
section 3.2). It is on by default.

- **Vault.** `backup.vault = "create"` (default) creates the vault `<application>-<environment>-<name>`
  encrypted with `kms_key_arn`; `"existing"` uses `backup.vault_arn` (same account and Region,
  already encrypted with `kms_key_arn`). Cross-Region copy is `backup.copy_to_vault_arn`, off by
  default.
- **Plan and selection.** One daily rule `daily` at `cron(0 5 ? * * *)` UTC keeps recovery points
  `backup.retention_days` (35). The one selection `eks` names this cluster by ARN. The backup role
  `<rendered>-backup` has `AWSBackupServiceRolePolicyForBackup`, which covers the cluster state and
  EBS and EFS persistent volumes. S3 persistent volumes need the S3 backup policies, which this module
  does not add (S3 CSI volumes then fail as child jobs).
- **What a recovery point holds.** A composite recovery point with one child for the cluster state
  (Kubernetes objects and cluster configuration: IAM role, VPC settings, logging, encryption, add-ons,
  access entries, node groups, Fargate profiles, Pod Identity associations) and one child per
  persistent volume provisioned by the EBS, EFS or S3 CSI driver. Container images, VPCs and
  auto-generated objects (nodes, events, leases, Jobs) are not included.
- **Prerequisites (caller).** AWS Backup needs no opt-in for EKS (the opt-in applies only to Aurora,
  Neptune and DocumentDB). `aws_backup_region_settings` is account and Region wide, out of scope. Authentication mode API is fixed here, which AWS Backup
  needs: it creates its own access entry for the backup role in the cluster. That entry is not
  managed by this module. Namespaced custom resources must support listing across all namespaces.
- **Not supported by AWS Backup:** in-tree or CSI-migrated volumes, S3 prefixes, EFS subpath mounts,
  cross-account EFS, FSx, Outposts. These produce failed child jobs and a `Partial` composite.
- **Restore procedure.** In AWS Backup, pick the composite recovery point of the vault and restore
  the cluster-state child to a new or existing cluster, then the persistent-volume children. Schedule
  a restore test (`storage/backup` `restore_testing`). The sandbox test lists the commands (B1).
- **Off switch.** A cluster that keeps no state can set `backup.create = false`.
- Backup job alarms and notifications belong to `storage/backup`; this module does not pass them.
- Deletion protection is on by default. A vault with recovery points cannot be destroyed until they
  are deleted.

#### Alarms

Off by default; `alarms.create = true` turns them on. Namespace `AWS/EKS`, dimension `ClusterName`
(assumed; the EKS docs do not name the dimension, O6), period 60 seconds, comparison
`GreaterThanOrEqualToThreshold`. If `etcd_db_in_use` stays in `INSUFFICIENT_DATA` while the cluster
runs, the dimension name is wrong.

| Key | Metric | Statistic | Default threshold | Datapoints | Missing data |
| --- | --- | --- | --- | --- | --- |
| `apiserver_5xx` | `apiserver_request_total_5XX` | Sum | 1 | 3 of 5 | notBreaching |
| `apiserver_throttled_429` | `apiserver_request_total_429` | Sum | 1 | 3 of 5 | notBreaching |
| `scheduler_errors` | `scheduler_schedule_attempts_ERROR` | Sum | 1 | 3 of 5 | notBreaching |
| `unschedulable_pods` | `scheduler_pending_pods_UNSCHEDULABLE` | Sum | 1 | 5 of 5 | notBreaching |
| `etcd_db_in_use` | `etcd_mvcc_db_total_size_in_use_in_bytes` | Maximum | 6000000000 (75 % of the 8 GB standard limit, 10^9 bytes per GB, O7) | 3 of 3 | missing |

Key state is not a metric. Alarm on KMS key-disabled events with an EventBridge rule in the caller
stack (O20).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (`hashicorp/aws`) | >= 6.75.0 |

Validated against `hashicorp/aws` 6.75.0 and Terraform 1.16.0 (mock tests only). No provider block,
no `region` input: the calling stack owns the provider and Region.

Child modules: `security/iam/role`, `observability/cloudwatch/log-group`,
`observability/cloudwatch/alarm`, `storage/backup` (same repository and tag).

## Usage Examples

### Minimal Working Example

```hcl
module "eks_cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks/cluster?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "core"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"

  kubernetes = { version = "1.33" }

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
  }

  access = {
    entries = {
      platform_admin = {
        principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
        policies = {
          cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" }
        }
      }
    }
  }
}
```

The minimal example has seven inputs, not three to five: the key, the Kubernetes version, the
network and one cluster-admin entry are required by the spec (D3, D7, R3).

### Complete Production Example

```hcl
module "eks_cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks/cluster?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "core"
  kms_key_arn = var.kms_key_arn
  tags        = { Owner = "platform-team" }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  kubernetes = {
    version           = "1.33"
    ip_family         = "ipv4"
    service_ipv4_cidr = "172.20.0.0/16"
  }

  network = {
    vpc_id             = "vpc-0123456789abcdef0"
    subnet_ids         = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb", "subnet-0cccccccccccccccc"]
    security_group_ids = ["sg-0aaaaaaaaaaaaaaaa"]
  }

  security_group = {
    create = true
    api_ingress = {
      vpn     = { cidr_ipv4 = "10.50.0.0/16", description = "Corporate VPN" }
      bastion = { security_group_id = "sg-0bbbbbbbbbbbbbbbb", description = "Bastion hosts" }
    }
  }

  endpoint = {
    private_access      = true
    public_access       = true
    public_access_cidrs = ["203.0.113.0/24"]
  }

  access = {
    bootstrap_cluster_creator_admin = false
    entries = {
      platform_admin = {
        principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
        user_name     = "platform-admin:{{SessionName}}"
        policies = {
          cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" }
        }
      }
      team_a = {
        principal_arn     = "arn:aws:iam::111122223333:role/team-a"
        kubernetes_groups = ["team-a"]
        policies = {
          edit = {
            policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
            scope_type = "namespace"
            namespaces = ["team-a"]
          }
        }
        tags = { Team = "team-a" }
      }
      self_managed_nodes = {
        principal_arn = "arn:aws:iam::111122223333:role/self-managed-nodes"
        type          = "EC2_LINUX"
      }
    }
  }

  logging = {
    types             = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
    retention_in_days = 365
  }

  control_plane = {
    event_ttl                   = "1h"
    terminated_pod_gc_threshold = 1000
    service_node_port_range     = { min_port = 30000, max_port = 32767 }
  }

  ha         = { zonal_shift = true }
  protection = { deletion_protection = true }

  backup = {
    retention_days    = 35
    copy_to_vault_arn = var.dr_vault_arn
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    disabled      = ["scheduler_errors"]
    thresholds    = { apiserver_throttled_429 = 50 }
  }
}
```

Both examples are in `examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the cluster name and the Application tag. Starts with a letter or digit; letters, digits, `-`, `_`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the cluster name `<application>-<environment>-<name>` (at most 100 characters). Changing it replaces the cluster. | `string` | **Required** | Yes |
| `tags` | Additional tags (at most 46); governance tags win. | `map(string)` | `{}` | No |
| `kms_key_arn` | Customer managed symmetric key ARN for API data, the log group and the backup vault. ARN form only. Changing it replaces the cluster. | `string` | **Required** | Yes |
| `permissions_boundary_arn` | Permissions boundary for the cluster role and the backup role. | `string` | `null` | No |
| `kubernetes` | `version` (required, standard support only), `ip_family`, `service_ipv4_cidr`. | `object({...})` | **Required** | Yes |
| `network` | `vpc_id`, `subnet_ids` (at least 2, 2 AZs), `security_group_ids`. | `object({...})` | **Required** | Yes |
| `security_group` | `create`, `api_ingress` TCP 443 rules. | `object({...})` | `{}` | No |
| `endpoint` | `private_access`, `public_access`, `public_access_cidrs`, `allow_any_cidr`. | `object({...})` | `{}` | No |
| `access` | `bootstrap_cluster_creator_admin`, `entries`. | `object({...})` | **Required** | Yes |
| `logging` | `types`, `retention_in_days`. | `object({...})` | `{}` | No |
| `control_plane` | `event_ttl`, `service_node_port_range`, `terminated_pod_gc_threshold`, `scheduler_scoring_strategy`. | `object({...})` | `{}` | No |
| `ha` | `zonal_shift`. | `object({...})` | `{}` | No |
| `protection` | `deletion_protection`. | `object({...})` | `{}` | No |
| `backup` | `create`, `vault`, `vault_arn`, `retention_days`, `schedule`, `copy_to_vault_arn`. | `object({...})` | `{}` | No |
| `alarms` | `create`, `sns_topic_arn`, `disabled`, `thresholds`. | `object({...})` | `{}` | No |

Object fields and defaults:

| Field | Default | Rule |
| --- | --- | --- |
| `kubernetes.version` | none | `^1\.[0-9]{2}$`; must be in EKS standard support |
| `kubernetes.ip_family` | `ipv4` | `ipv4` or `ipv6`; replaces the cluster |
| `kubernetes.service_ipv4_cidr` | `null` (EKS picks 10.100.0.0/16 or 172.20.0.0/16) | ipv4 only; /12 to /24 inside 10.0.0.0/8, 172.16.0.0/12 or 192.168.0.0/16; no overlap with any VPC IPv4 CIDR; replaces the cluster |
| `network.vpc_id` | none | `vpc-` ID; DNS support and DNS hostnames on |
| `network.subnet_ids` | none | At least 2 distinct; in the VPC; at least 2 AZs; at least 6 free IPs each; not Outposts; not AZ IDs `use1-az3`, `usw1-az2`, `cac1-az3` |
| `network.security_group_ids` | `[]` | `sg-` IDs; with the module's group at most 4 |
| `security_group.create` | `true` | |
| `security_group.api_ingress` | `{}` | Key `^[a-z][a-z0-9_-]{0,63}$`; exactly one of `cidr_ipv4`, `cidr_ipv6`, `prefix_list_id`, `security_group_id`; optional `description`; needs `create = true` |
| `endpoint.private_access` | `true` | At least one of private and public |
| `endpoint.public_access` | `false` | Needs `public_access_cidrs` |
| `endpoint.public_access_cidrs` | `[]` | At most 40; network CIDRs; empty while public is off; IPv6 only on an ipv6 cluster |
| `endpoint.allow_any_cidr` | `false` | Required for `0.0.0.0/0` or `::/0` |
| `access.bootstrap_cluster_creator_admin` | `false` | ForceNew in the provider |
| `access.entries.<key>.principal_arn` | none | IAM role or user ARN; no STS session or service-linked role; unique; non-STANDARD must be a same-account role |
| `access.entries.<key>.type` | `STANDARD` | `STANDARD`, `EC2`, `EC2_LINUX`, `EC2_WINDOWS`, `FARGATE_LINUX`, `HYBRID_LINUX`, `HYPERPOD_LINUX` |
| `access.entries.<key>.user_name` | `null` (EKS generates it) | STANDARD only; not `system:`, `eks:`, `aws:`, `amazon:`, `iam:`; a colon before `{{SessionName}}` |
| `access.entries.<key>.kubernetes_groups` | `[]` | STANDARD only; distinct |
| `access.entries.<key>.policies.<key>` | `{}` | STANDARD only; `policy_arn` in the EKS access policy list; `scope_type` `cluster` (default) or `namespace` with `namespaces` |
| `access.entries.<key>.tags` | `{}` | At most 46 together with `tags` |
| `logging.types` | all five | Subset of `api`, `audit`, `authenticator`, `controllerManager`, `scheduler`; empty creates no log group |
| `logging.retention_in_days` | `90` | CloudWatch Logs retention values; 0 never expires |
| `control_plane.event_ttl` | `null` (EKS default 1h) | Single-unit duration from 10m to 60m |
| `control_plane.service_node_port_range` | `null` (30000 to 32767) | Ports 10260 to 32767, `min_port <= max_port` |
| `control_plane.terminated_pod_gc_threshold` | `null` | 0 to 12500 |
| `control_plane.scheduler_scoring_strategy` | `null` | `type` `LeastAllocated` (default) or `MostAllocated`; `resource_weights` 1 to 100 |
| `ha.zonal_shift` | `true` | |
| `protection.deletion_protection` | `true` | Set false and apply before destroy or replacement |
| `backup.create` | `true` | `false` calls no backup child |
| `backup.vault` | `create` | `create` with no `vault_arn`, or `existing` with `vault_arn` |
| `backup.vault_arn` | `null` | Backup vault ARN in this account and Region, encrypted with `kms_key_arn` |
| `backup.retention_days` | `35` | Whole number >= 1 |
| `backup.schedule` | `cron(0 5 ? * * *)` | `cron(...)` expression, UTC |
| `backup.copy_to_vault_arn` | `null` | Backup vault ARN; copies each recovery point with the same retention |
| `alarms.create` | `false` | |
| `alarms.sns_topic_arn` | `null` | SNS topic ARN |
| `alarms.disabled` | `[]` | Known alarm keys only |
| `alarms.thresholds` | `{}` | Known alarm keys only; values above 0 |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Cluster ID (the cluster name). | No |
| `name` | Cluster name `<application>-<environment>-<name>`. | No |
| `arn` | Cluster ARN. | No |
| `endpoint` | Kubernetes API server endpoint URL. | No |
| `kms_key_arn` | Key ARN read back from the cluster encryption configuration. | No |
| `role_arn` | Cluster IAM role ARN. | No |
| `oidc_issuer_url` | OIDC issuer URL for `security/iam/identity-provider`; null when EKS returns no identity block. | No |
| `cluster_security_group_id` | EKS-created cluster security group; allow ingress from it on downstream databases and caches. | No |
| `security_group_id` | The module's additional security group; null when `security_group.create = false`. | No |
| `certificate_authority_data` | Base64 cluster CA data (public). | No |
| `kubernetes_version` | Kubernetes minor version. | No |
| `platform_version` | EKS platform version. | No |
| `vpc_id` | Cluster VPC ID. | No |
| `log_group_arn` | Control-plane log group ARN; null when logging is off. | No |
| `log_group_name` | `/aws/eks/<cluster>/cluster`; null when logging is off. | No |
| `backup_plan_arn` | Backup plan ARN; null when `backup.create = false`. | No |
| `backup_vault_arn` | Backup vault ARN (created or existing); null when `backup.create = false`. | No |
| `access_entry_arns` | Map of access entry key to ARN. | No |
| `alarm_arns` | Map of alarm key to alarm ARN; empty when alarms are off. | No |

Baseline deviation: the module exports maps for its multi-resource parts (`access_entry_arns`,
`alarm_arns`).

## Ownership and lifecycle

- Backup recreation: a changed `name`, `application` or `environment` also replaces the backup
  vault, plan and role; a changed `kms_key_arn` replaces the created vault.
- Recreation (standard 05): a changed `name`, `application`, `environment`, `kms_key_arn`,
  `kubernetes.ip_family`, `kubernetes.service_ipv4_cidr` or `access.bootstrap_cluster_creator_admin`
  replaces the cluster and everything in it. A changed `principal_arn` or `type` replaces the access
  entry; a changed `scope_type` or `namespaces` replaces the policy association (brief access gap).
- Deleting the cluster deletes its node groups and Fargate profiles first. Version upgrades cannot be
  rolled back after 7 days. `kubernetes.version` is required, so nothing upgrades implicitly.
- The log group can outlive a deleted cluster if EKS writes late events; a recreated cluster with
  the same name then fails on the existing group. Delete or import the group first.
- The module never adds rules to the EKS-created cluster security group.

## Known caveats

- The `AWS/EKS` alarm dimension (`ClusterName`, O6), the K2 log writer principal (O5) and whether the
  secrets key needs more than the grant EKS creates (O4) are unverified; the sandbox test confirms them.
- Wavelength subnets cannot be detected from the subnet data source and are not rejected at plan time.
- The control-plane tuning values are checked against the documented ranges only; version-specific
  limits come from EKS at apply.
- What access policy AWS Backup gives its own access entry, and whether the backup role needs more
  than `AWSBackupServiceRolePolicyForBackup` for the cluster state, are not verified; the sandbox
  test (B1) confirms them.
- The deployer IAM permissions (EKS, IAM, CloudWatch Logs, EC2 security groups, KMS, AWS Backup) are not verified
  against the Service Authorization Reference (O26).
- Unit tests use a mocked provider (account 111122223333); data source values are pinned by
  `override_data`, so AWS behaviour is not exercised.

## Quotas and failure modes

| Limit or failure | Value or effect | Module behaviour |
| --- | --- | --- |
| Control-plane security groups per cluster | 4 | Checked at plan time |
| Public endpoint CIDRs per cluster | 40 | Checked at plan time |
| Clusters per Region, access entries per cluster | Account quotas | Not checked; see <https://docs.aws.amazon.com/general/latest/gr/eks.html> |
| Key disabled or grant revoked | Cluster becomes unrecoverable (EKS KMS page) | Inline check at plan; EventBridge rule is the caller's job |
| Missing K1 statement | Control-plane log delivery stops silently | Not detectable by the module |
| etcd database at the 8 GB limit | Cluster turns read-only | `etcd_db_in_use` alarm at 75 % |
| Unsupported persistent volume | Failed child job, `Partial` composite recovery point | Backup job alarms in `storage/backup` |

## AWS references

- EKS envelope encryption: <https://docs.aws.amazon.com/eks/latest/userguide/envelope-encryption.html>
- Enabling KMS on a cluster (deployer `kms:CreateGrant`): <https://docs.aws.amazon.com/eks/latest/userguide/enable-kms.html>
- Control-plane logs: <https://docs.aws.amazon.com/eks/latest/userguide/control-plane-logs.html>
- CloudWatch Logs KMS key policy: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html>
- Endpoint access: <https://docs.aws.amazon.com/eks/latest/userguide/cluster-endpoint.html>
- Access entries: <https://docs.aws.amazon.com/eks/latest/userguide/creating-access-entries.html>
- Access policies: <https://docs.aws.amazon.com/eks/latest/userguide/access-policy-permissions.html>
- Network requirements: <https://docs.aws.amazon.com/eks/latest/userguide/network-reqs.html>
- Cluster IAM role: <https://docs.aws.amazon.com/eks/latest/userguide/cluster-iam-role.html>
- Upgrade policy: <https://docs.aws.amazon.com/eks/latest/userguide/view-upgrade-policy.html>
- Provisioned control plane and etcd limits: <https://docs.aws.amazon.com/eks/latest/userguide/eks-provisioned-control-plane.html>
- CloudWatch vended metrics: <https://docs.aws.amazon.com/eks/latest/userguide/cloudwatch.html>
- Zonal shift: <https://docs.aws.amazon.com/eks/latest/userguide/zone-shift.html>
- Security best practices: <https://docs.aws.amazon.com/eks/latest/best-practices/security.html>
- Quotas: <https://docs.aws.amazon.com/general/latest/gr/eks.html>
- AWS Backup for EKS: <https://docs.aws.amazon.com/aws-backup/latest/devguide/eks-backups.html>
