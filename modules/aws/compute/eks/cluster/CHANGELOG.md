# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

Breaking rewrite of `compute/eks/cluster` to the AWS module standard. No `moved` or `removed`
blocks are provided (standard 05). Plan for the state steps and recreations below before upgrading
an existing cluster, and read the plan before you apply.

### Breaking changes

- Inputs are reshaped into `kubernetes`, `network`, `security_group`, `endpoint`, `access`,
  `logging`, `control_plane`, `ha`, `protection`, `backup` and `alarms`. Removed flat inputs:
  `cluster_version`, `subnet_ids`, `security_group_ids`, `endpoint_public_access`,
  `public_access_cidrs`, `log_types`, `log_retention_in_days`, `deletion_protection`,
  `authentication_mode`, `bootstrap_cluster_creator_admin_permissions`, `upgrade_support_type`,
  `enable_default_addons`, `enable_lb_controller_role`, `addon_versions`.
- `name` is required and the cluster name is always `<application>-<environment>-<name>`.
  Governance tags (`Application`, `Environment`, `Name`, `ManagedBy = "Terraform"`) win over caller
  tags.
- Authentication mode is fixed to `API`, the upgrade policy to `STANDARD` (no extended support) and
  `kubernetes.version` must be in standard support.
- Add-ons, Pod Identity associations and the add-on IAM roles and policies (`add_ons.tf` and the
  add-on part of `iam.tf`) are removed from this module. Applying destroys them. Remove them from
  state with `terraform state rm` first if they must survive until the `compute/eks/addon` module
  exists.
- The cluster role moves from `aws_iam_role.eks_cluster` (`<old rendered name>-eks-cluster`) to
  `module.cluster_role` (`security/iam/role`, `<rendered>-cluster`). With the new role ARN and
  `bootstrap_self_managed_addons = true`, expect the plan to replace the cluster; check the plan.
- The legacy wrapper `compute/eks` (`main.tf` calling `./cluster` and `./node_group`) and the old
  `compute/eks/node_group` are deleted. Call `compute/eks/cluster` directly.

### State migration: control-plane log group

The log group moved from `aws_cloudwatch_log_group.eks_cluster` to
`module.log_group[0].aws_cloudwatch_log_group.this` (`observability/cloudwatch/log-group`). The
name `/aws/eks/<cluster>/cluster` does not change. The old group has
`deletion_protection_enabled = true`, so letting Terraform recreate it fails on the delete, and the
new group would collide with the old name. Move it in state before the first apply on the new
version (only when `logging.types` is not empty):

```sh
terraform state mv \
  'module.<your call>.aws_cloudwatch_log_group.eks_cluster' \
  'module.<your call>.module.log_group[0].aws_cloudwatch_log_group.this'
```

After the move the plan updates the group in place: `deletion_protection_enabled` becomes `false`,
retention follows `logging.retention_in_days` (default 90) and the tags gain `ManagedBy`. If the
cluster is replaced with the same name, the group is kept and reused.

### Added

- AWS Backup of the cluster through `storage/backup` (on by default): vault encrypted with
  `kms_key_arn` or an existing vault, one daily rule kept 35 days, selection `eks` by cluster ARN,
  optional cross-Region copy. Outputs `backup_plan_arn` and `backup_vault_arn`. AWS Backup needs no
  opt-in for EKS.
- Inline key check, plan-time validation with negative tests, access entries with policy
  associations, an additional control-plane security group, and alarms `apiserver_5xx`,
  `apiserver_throttled_429`, `scheduler_errors`, `unschedulable_pods`, `etcd_db_in_use` (off by
  default).
- `tests/sandbox/integration.tftest.hcl` (written, not run).
