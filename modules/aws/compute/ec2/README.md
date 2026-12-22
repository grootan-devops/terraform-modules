# AWS EC2 Module

Runs EC2 instances as one launch template plus one Auto Scaling group over the caller's private
subnets. A single instance is a group of one (`group.min_size = group.max_size = 1`,
`ha.multi_az = false`). The launch template requires IMDSv2, encrypts every volume it launches with
the caller's KMS key, gives no public IP, puts the security groups on one network interface and tags
instances, volumes and network interfaces at launch. The group replaces unhealthy instances, attaches
load balancer target groups as traffic sources, and rolls every launch template change out with an
instance refresh that can roll back. The module also owns the instance profile, the instance role
(through `security/iam/role`), a default-deny instance security group, EBS backup through
`storage/backup`, and optional CloudWatch alarms. Scaling policies are not here: the group name and
ARN are outputs for `management/auto-scaling`.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_launch_template.this` (IMDSv2 required, one network interface, encrypted root and data volumes, launch-time tags, `update_default_version = true`) | `launch_template.tf` | Always |
| `aws_autoscaling_group.this` (numbered template version or mixed instances policy, `traffic_source`, instance refresh, warm pool, capacity reservation preference, group metrics) | `autoscaling_group.tf` | Always |
| `aws_iam_instance_profile.this` | `instance_profile.tf` | Always |
| `module.role` (`security/iam/role`, trust `ec2.<partition DNS suffix>`) | `iam.tf` | `instance_profile.role_name = null` (default) |
| `aws_security_group.this` (no rules: default-deny) | `security_group.tf` | `security_group.create = true` (default) |
| `aws_vpc_security_group_ingress_rule.this`, `aws_vpc_security_group_egress_rule.this` | `security_group.tf` | One per `security_group.ingress` and `.egress` key |
| `module.backup` (`storage/backup`: vault, plan, tag selection `ebs`) | `backup.tf` | `backup.create = true` (default) |
| `module.alarms` (`observability/cloudwatch/alarm`), `check.alarm_notifications` (warning) | `alarms.tf` | `alarms.create = true` |
| `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check) |
| `data.aws_ssm_parameter.ami` (read without decryption, `String` only) | `data.tf` | `image.ssm_parameter_name` is set |
| `data.aws_ami.this` (by `image-id` filter) | `data.tf` | Always |
| `data.aws_subnet.this["<index>"]` | `data.tf` | One per subnet |
| `data.aws_ec2_instance_type.this["<type>"]` | `data.tf` | One per instance type |
| `data.aws_lb_target_group.this["<label>"]` | `data.tf` | One per `target_group_arns` entry |
| `data.aws_iam_role.existing` | `data.tf` | `instance_profile.role_name` is set |

Owned: the launch template, group, instance profile, instance role, instance security group and its
rules, the backup vault and plan (through the child), alarms. Referenced: the KMS key, VPC, subnets,
caller security groups, AMI, target groups, placement group, key pair, capacity reservations, an
existing role, an existing backup vault, the SNS topic.

Not used: `aws_instance` (a bare instance has no replacement path and ignores later template
changes), `aws_ebs_volume`, `aws_volume_attachment`, `aws_eip` (a stateful singleton is a different
module), `aws_launch_configuration` (legacy; accounts created on or after 2024-10-01 cannot create
them), `aws_autoscaling_attachment` and `aws_autoscaling_traffic_source_attachment` (they conflict
with the inline `traffic_source`), lifecycle hooks and notifications (no target in scope), and the
account-wide settings below.

Names:

| Resource | Name |
| --- | --- |
| Launch template, Auto Scaling group, instance profile | `<rendered>` = `<application>-<environment>-<name>` (at most 100 characters, checked at plan) |
| Instance role | `<rendered>` (the `iam/role` child truncates above 64 characters with a hash) |
| Instance security group (immutable `name`) | `<rendered>-instance` |
| Security group rules (`Name` tag) | `<rendered>-instance-<key>` |
| Backup vault and plan | `<rendered>` (the backup child truncates above 50 characters); backup role `<rendered>-backup` |
| Alarms | `<rendered>-<alarm key>` |

Defaults (the same in every environment; `environment` is a label only):

| Setting | Default | Notes |
| --- | --- | --- |
| `instance.types` | `["t3.micro"]` | More than one type, or any `purchase` field, uses a mixed instances policy. |
| `group.min_size`, `group.max_size`, `group.desired_capacity` | `2`, `4`, `null` | `null` leaves capacity to the group and to scaling policies; Terraform does not reset it. |
| `ha.multi_az` | `true` | Subnets in at least 2 AZs and `min_size >= 2`. |
| `ha.az_distribution` | `balanced-best-effort` | |
| Health check | `EC2`, or `ELB` when `target_group_arns` is set; grace period 300 s | |
| `metadata` | `http_tokens = required` (fixed), `http_endpoint = enabled`, `hop_limit = 1`, `instance_tags = disabled` | Hop limit 2 for container hosts. |
| Public IP | `false` | `network.associate_public_ip_address = true` opts in. |
| `root_volume` | AMI size, `gp3`, encrypted with `kms_key_arn`, deleted on termination | |
| `data_volumes` | none | Encrypted with `kms_key_arn`; `delete_on_termination = true`. |
| `instance.detailed_monitoring` | `false` | The `AutoScalingGroupName` dimension works with basic monitoring. |
| Group metrics | 8 core metrics at 1 minute (free) | `GroupInServiceInstances` is needed by two alarms. |
| `instance_refresh` | on, Rolling, min 90, max 100, auto rollback on | |
| `warm_pool.create` | `false` | |
| `security_group` | created, no rules | Default-deny both ways. |
| `instance_profile` | new role with `AmazonSSMManagedInstanceCore` | |
| `backup.create` | `true`, vault `create`, daily `cron(0 5 ? * * *)` UTC, 35 days, no copy | |
| `alarms.create` | `false` | |

### Security & Compliance Guardrails

- **Encryption at rest.** `kms_key_arn` is required. Every block device mapping of the launch
  template (root and each `data_volumes` entry) sets `encrypted = true` and `kms_key_id =
  kms_key_arn`, so encryption does not depend on the account's EBS encryption-by-default setting or
  key. `snapshot_id` is never set. The module creates no key, key policy, alias or grant.
- **Inline key check** (`data.tf`, standard 03 section 3.3): the key must be enabled, customer
  managed, `SYMMETRIC_DEFAULT` (EBS supports only symmetric keys), `ENCRYPT_DECRYPT`, in the caller's
  account, and in the stack's partition and Region. Aliases and AWS managed keys (`aws/ebs`) are
  rejected by the variable validation. EBS authenticates the key asynchronously, so an invalid or
  disabled key would otherwise surface only when volumes fail to create. When the key is created in
  the same apply, Terraform runs the check at apply; it holds on every later plan.
- **IMDSv2 only.** `metadata_options.http_tokens` is fixed to `required` and is not an input.
  Launch template values outrank the account's instance metadata defaults and the AMI setting.
- **No public exposure by default.** No public IP; explicit `false` overrides a subnet that maps
  public IPs on launch. The instance security group has no ingress and no egress rule unless listed;
  ingress from `0.0.0.0/0` or `::/0` needs `security_group.allow_public_ingress = true`. A launch
  template with no group would fall back to the VPC default group, so at least one group is required.
- **Access.** No key pair is created. Access is SSM Session Manager through the default
  `AmazonSSMManagedInstanceCore` policy. That AWS managed policy uses `Resource: "*"` in its
  statements (an AWS API requirement for the SSM agent actions); pass `managed_policy_arns = {}` and
  your own policies to replace it. The agent needs outbound HTTPS (VPC endpoints or NAT): add an
  egress rule.
- **IAM exclusivity.** The role module removes every policy not passed through
  `instance_profile.managed_policy_arns` and `inline_policies`. With an existing role
  (`instance_profile.role_name`), the module attaches nothing; the role's trust policy must name
  `ec2.amazonaws.com` (checked at plan). `permissions_boundary_arn` is passed to the instance role and
  to the backup role. No guardrails (SCP, deny policies) are created.
- **Secrets.** There is no secret input. `instance.user_data` is plain text stored in the launch
  template and in state: never put credentials in it. An SSM AMI parameter is read without
  decryption and must be a `String`.
- **AMI checks at plan.** The AMI must be `available`, have an EBS root, match each instance type's
  architecture, and have no EBS mapping besides the root (such volumes would not be encrypted with
  the key; see Known caveats).
- **Logging.** The module creates no log group (standard 03 section 3.7 does not apply: instances
  ship logs through an agent the caller configures). Detailed monitoring is an input.
- **Account-wide settings are not managed** (user decision): EBS encryption by default and the
  default EBS key (Region-specific), instance metadata defaults, Region capacity settings, the Auto
  Scaling service-linked role, AWS Backup service opt-in. The module's correctness does not depend
  on them because every value is set at launch.
- Security references: [EC2 security](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-security.html),
  [EC2 Auto Scaling security](https://docs.aws.amazon.com/autoscaling/ec2/userguide/security.html),
  [Well-Architected security pillar](https://docs.aws.amazon.com/wellarchitected/latest/security-pillar/welcome.html),
  [EBS encryption requirements](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-encryption-requirements.html),
  [Instance metadata options](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configuring-instance-metadata-options.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.16.0 (argument names checked against
`terraform providers schema -json` for that version). The composition test uses
`override_during = plan` and needs Terraform 1.11 or later. The module declares no `provider` block
and no `region` input; the calling stack's provider sets the Region. Child modules (same repository
and release): `security/iam/role`, `storage/backup`, `observability/cloudwatch/alarm`.

## Usage Examples

### Minimal Working Example

```hcl
module "ec2" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "web"
  kms_key_arn = module.kms.arn

  network = {
    vpc_id     = module.vpc.id
    subnet_ids = module.vpc.subnet_ids["private"]
  }

  image = {
    ssm_parameter_name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
  }

  security_group = {
    egress = {
      https = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" }
    }
  }
}
```

### Complete Production Example

```hcl
module "ec2" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "web"
  kms_key_arn = module.kms.arn
  tags        = { Team = "storefront" }

  network = {
    vpc_id     = module.vpc.id
    subnet_ids = module.vpc.subnet_ids["private"]
  }

  image    = { ssm_parameter_name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64" }
  instance = { types = ["m7i.large", "m6i.large"] }

  root_volume  = { size = 30 }
  data_volumes = { data = { device_name = "/dev/sdf", size = 100, throughput = 250 } }

  security_group = {
    ingress = { alb = { ip_protocol = "tcp", from_port = 8080, to_port = 8080, referenced_security_group_id = var.alb_security_group_id } }
    egress  = { https = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" } }
  }

  group             = { min_size = 3, max_size = 9, default_instance_warmup = 120 }
  purchase          = { on_demand_base_capacity = 2, on_demand_percentage_above_base = 70, spot_allocation_strategy = "price-capacity-optimized" }
  target_group_arns = { web = var.target_group_arn }
  instance_refresh  = { max_healthy_percentage = 120, instance_warmup = 120 }
  backup            = { copy_to_vault_arn = var.dr_vault_arn }
  alarms            = { create = true, sns_topic_arn = var.sns_topic_arn, thresholds = { cpu_high = 80 } }
}
```

`examples/minimal` and `examples/complete` are runnable roots; the complete one also creates the key
with `security/kms` and statements KP1 and KP2.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name and the `Application` tag. Letters, digits, `_ -`; must not start with `sg-`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the rendered name. Letters, digits, `_ -`. Rendered name at most 100 characters. Renaming replaces the fleet. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN or key ID (no alias) in the caller's account, partition and Region. Encrypts every volume and the backup vault the module creates. | `string` | **Required** | Yes |
| `network` | `vpc_id` (`vpc-...`), `subnet_ids` (non-empty, unique `subnet-...`, all in `vpc_id`), `security_group_ids` (`[]`; unique `sg-...`), `associate_public_ip_address` (`false`). | `object({...})` | **Required** | Yes |
| `image` | Exactly one of `id` (`ami-...`) or `ssm_parameter_name` (starts with `/`, a `String` parameter). Resolved to an AMI ID at plan. | `object({...})` | **Required** | Yes |
| `tags` | Additional tags. At most 46 (45 besides the module tags when `backup.create`, because volumes also carry `Backup`); keys 1 to 128 characters, not `aws:`; values at most 256. Governance tags win. | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | IAM policy ARN set as the permissions boundary of the instance role and the backup role. | `string` | `null` | No |
| `security_group` | `create` (`true`), `allow_public_ingress` (`false`), `ingress` and `egress`: maps keyed `^[a-z][a-z0-9_-]{0,63}$` of `{ ip_protocol, from_port, to_port, cidr_ipv4, cidr_ipv6, prefix_list_id, referenced_security_group_id, description }`. See V6, V7, V30. | `object({...})` | `{}` | No |
| `instance` | `types` (`["t3.micro"]`), `key_name`, `user_data` (plain text, at most 16 KB base64-encoded, no secrets), `ebs_optimized` (`null`), `detailed_monitoring` (`false`), `cpu_credits` (`null`, `standard` or `unlimited`). | `object({...})` | `{}` | No |
| `root_volume` | `size` (`null` = AMI size), `type` (`gp3`; `standard`, `gp2`, `gp3`, `io1`, `io2`), `iops`, `throughput`. Encrypted, deleted on termination. | `object({...})` | `{}` | No |
| `data_volumes` | Map keyed `^[a-z][a-z0-9_-]{0,63}$` of `{ device_name, size, type (gp3), iops, throughput, delete_on_termination (true) }`. Encrypted; no snapshot source. | `map(object({...}))` | `{}` | No |
| `metadata` | `http_endpoint` (`enabled`), `hop_limit` (`1`, 1 to 64), `instance_tags` (`disabled`). `http_tokens` is fixed `required`. | `object({...})` | `{}` | No |
| `instance_profile` | `role_name` (`null` creates the role; set uses an existing role), `managed_policy_arns` (`null` = `{ ssm = AmazonSSMManagedInstanceCore }`, `{}` = none), `inline_policies` (`{}`), `path` (`/`). | `object({...})` | `{}` | No |
| `placement` | `group_name`: an existing placement group (`null`). | `object({...})` | `{}` | No |
| `group` | `min_size` (`2`), `max_size` (`4`), `desired_capacity` (`null`), `health_check_type` (`null` = derived), `health_check_grace_period` (`300`), `default_instance_warmup`, `termination_policies` (`[]`), `protect_from_scale_in` (`false`), `max_instance_lifetime`, `wait_for_capacity_timeout` (`10m`), `group_metrics` (8 core metrics), `service_linked_role_arn`. | `object({...})` | `{}` | No |
| `ha` | `multi_az` (`true`), `az_distribution` (`balanced-best-effort`). | `object({...})` | `{}` | No |
| `purchase` | `on_demand_base_capacity`, `on_demand_percentage_above_base`, `on_demand_allocation_strategy`, `spot_allocation_strategy`, `spot_instance_pools`, `spot_max_price`; all `null` = pure On-Demand. | `object({...})` | `{}` | No |
| `target_group_arns` | Label to target group ARN (`elbv2` traffic sources), same account, Region and VPC, at most 50. | `map(string)` | `{}` | No |
| `capacity_reservation` | `preference` (`null` omits it), `ids` (`cr-...`) or `resource_group_arns` (not both). | `object({...})` | `{}` | No |
| `instance_refresh` | `enabled` (`true`), `min_healthy_percentage` (`90`), `max_healthy_percentage` (`100`), `instance_warmup`, `auto_rollback` (`true`), `skip_matching` (`false`), `checkpoint_percentages`, `checkpoint_delay`, `scale_in_protected_instances` (`Ignore`), `standby_instances` (`Ignore`), `alarm_names` (`[]`). | `object({...})` | `{}` | No |
| `warm_pool` | `create` (`false`), `pool_state` (`Stopped` or `Running`), `min_size` (`0`), `max_group_prepared_capacity`, `reuse_on_scale_in` (`false`). | `object({...})` | `{}` | No |
| `backup` | `create` (`true`), `vault` (`create` or `existing`), `vault_arn`, `retention_days` (`35`), `schedule` (`cron(0 5 ? * * *)`), `copy_to_vault_arn` (`null`). | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`); keys in the Alarms section. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Auto Scaling group ID (equals the name). The group is the primary resource. | No |
| `arn` | Auto Scaling group ARN. | No |
| `name` | Auto Scaling group name `<application>-<environment>-<name>`. | No |
| `autoscaling_group_name` | Same as `name`; the contract for `management/auto-scaling`. | No |
| `autoscaling_group_arn` | Same as `arn`. | No |
| `launch_template_id` | Launch template ID. | No |
| `launch_template_arn` | Launch template ARN. | No |
| `launch_template_latest_version` | Numbered version the group is pinned to (known after apply). | No |
| `role_arn` | Instance role ARN (created or existing). | No |
| `role_name` | Instance role name. | No |
| `instance_profile_arn` | Instance profile ARN. | No |
| `instance_profile_name` | Instance profile name. | No |
| `security_group_id` | Module security group ID; `null` when `security_group.create = false`. | No |
| `ami_id` | AMI ID the launch template uses. | No |
| `kms_key_arn` | The caller's key, read back by the inline key check. Never null. | No |
| `alarm_arns` | Alarm key to ARN; `{}` when alarms are off. | No |
| `backup_plan_arn` | Backup plan ARN; `null` when `backup.create = false`. | No |
| `backup_vault_arn` | Backup vault ARN (created or existing); `null` when `backup.create = false`. | No |
| `backup_tag` | `{ key = "Backup", value = <rendered> }` on every launch-time volume; `null` when `backup.create = false`. | No |

## Caller key policy statements

The module changes no key policy. Create the key with `security/kms` and add these statements
(sources: [Required KMS key policy for encrypted volumes](https://docs.aws.amazon.com/autoscaling/ec2/userguide/key-policy-requirements-EBS-encryption.html),
[How Amazon EBS uses AWS KMS](https://docs.aws.amazon.com/kms/latest/developerguide/services-ebs.html)).

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| KP1 | Auto Scaling service-linked role `arn:<partition>:iam::<account>:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling`, or the custom-suffix role in `group.service_linked_role_arn` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey` | None | `key_user_arns = { asg_slr = <role arn> }` (gives the symmetric key-user actions) |
| KP2 | Same role | `kms:CreateGrant` | `Bool kms:GrantIsForAWSResource = true` | `grant_user_arns = { asg_slr = <role arn> }` (adds `kms:ListGrants` and `kms:RevokeGrant` under the same condition) |
| KP3 | Deployer role (Terraform) | `kms:DescribeKey` for the inline key check | None | An IAM policy on the deployer; the account-root `kms:*` statement of `security/kms` delegates to IAM |
| KP4 | AWS Backup service role (when `backup.create`) | `AWSBackupServiceRolePolicyForBackup` carries `kms:DescribeKey`, `kms:CreateGrant` (`GrantIsForAWSResource`), and `kms:GenerateDataKeyWithoutPlaintext`, `kms:ReEncryptTo`, `kms:ReEncryptFrom` with `ForAnyValue:StringEquals kms:EncryptionContextKeys = aws:ebs:id` and `StringLike kms:ViaService = ec2.*.amazonaws.com` | As listed | None while the key policy keeps the account-root `kms:*` statement. If a caller removes it, add the backup role as a key user in a later apply than the role's creation |

The instance role needs no KMS permission for EBS: EC2 uses the instance's identity-only role
(`arn:<partition>:iam::<account>:role/aws:ec2-infrastructure/<instance id>`). Notes:

- **Sequencing.** AWS creates the default service-linked role with the first Auto Scaling group in
  the account. A key policy that names a role that does not exist yet fails with an invalid
  principal (standard 05). Create the service-linked role (or the custom-suffix one) in the account
  foundation stack before the key, then apply this module. If the first apply fails on an invalid
  principal or on a profile that is not yet visible (IAM eventual consistency), apply again.
- With a custom-suffix role, do not delete and recreate it after a grant names it, and give the
  deployer `iam:PassRole` on it.
- A key policy or SCP that denies by network location (`aws:SourceIp`, `aws:VpcSourceIp`,
  `aws:SourceVpc`, `aws:SourceVpce`) must exempt the identity-only role, or launches fail.
- Optional hardening not expressible through `key_user_arns`: `kms:ViaService =
  ec2.<region>.amazonaws.com` with `kms:CallerAccount`.
- Multi-Region keys (`mrk-`) are accepted by the input pattern but not verified for EBS (sandbox).

## Alarms

Off by default. `alarms.create = true` creates these through `observability/cloudwatch/alarm`, each
with the dimension `AutoScalingGroupName = <group name>`. `thresholds` overrides by key, `disabled`
skips keys; unknown keys fail. The two `AWS/AutoScaling` alarms need `GroupInServiceInstances` in
`group.group_metrics` (on by default).

| Key | Namespace, metric | Statistic, period, evaluation | Operator, default threshold | Missing data | Present when | What to do |
| --- | --- | --- | --- | --- | --- | --- |
| `in_service_instances_low` | `AWS/AutoScaling` `GroupInServiceInstances` | Minimum, 60 s, 5 of 5 | `<`, `group.min_size` | breaching | `min_size >= 1` | Check activity history for failed launches; roll back the last template change. |
| `max_capacity_reached` | `AWS/AutoScaling` `GroupInServiceInstances` | Maximum, 300 s, 3 of 3 | `>=`, `group.max_size` | notBreaching | `max_size > min_size` | Raise `max_size` or use larger types. |
| `status_check_failed` | `AWS/EC2` `StatusCheckFailed` | Maximum, 60 s, 2 of 2 | `>=`, 1 | notBreaching | Always | Check the system log, AMI and user data. |
| `cpu_high` | `AWS/EC2` `CPUUtilization` | Average, 300 s, 3 of 3 | `>`, 90 | notBreaching | Always | Scale out or use larger types; burstable types may be out of credits. |

Load balancer target health belongs to `network/alb`; backup job alarms belong to `storage/backup`.
Sources: [Auto Scaling metrics](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-metrics.html),
[EC2 metrics](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/viewing_metrics_with_cloudwatch.html).
Periods, evaluation counts and the CPU threshold are module decisions.

## Backup and restore

- EBS has no native point-in-time recovery or versioning, so the module backs volumes up with AWS
  Backup through `storage/backup` (standard 03 section 3.2). `backup.vault = "create"` creates a vault
  encrypted with `kms_key_arn`; `"existing"` uses `backup.vault_arn` (one owner per vault, so several
  fleets share one vault this way). Cross-Region copy is `backup.copy_to_vault_arn`, off by default.
- **Selection.** The launch template tags every launch-time volume with `Backup = <rendered>`
  (output `backup_tag`); the plan has one selection `ebs` with that tag condition and no resource
  list. The tag is on volumes only, so the selection never matches the instances themselves.
- EBS recovery points keep the source volume's encryption (`kms_key_arn`); KP4 covers the service
  role. Tag-based selection depends on the AWS Backup opt-in for EBS in the Region, which is account
  wide and not managed here.
- A stateless fleet that keeps no data on EBS can set `backup.create = false`.
- **Restore procedure.** In AWS Backup, pick an EBS recovery point of the vault and start a restore
  job to a new volume in the AZ of the target instance, then attach it to an instance (or use it to
  build an AMI for the launch template). The restored volume stays encrypted with the key. Schedule a
  restore test (`storage/backup` `restore_testing`). The AWS Backup EBS restore page
  (`https://docs.aws.amazon.com/aws-backup/latest/devguide/restoring-ebs.html`) was not read for this
  release; check it before relying on these steps.

## Integration

| With | Direction | Wiring |
| --- | --- | --- |
| `network/vpc` | Input | `network.vpc_id = id`, `network.subnet_ids = subnet_ids["private"]`. Every subnet must be in the VPC (checked). |
| `network/alb` target groups | Input | `target_group_arns = { label = arn }`, attached as `traffic_source` type `elbv2`; health check `ELB`. Add an ingress rule from the load balancer security group (`referenced_security_group_id`) on the target port. |
| `security/kms` | Input | `kms_key_arn = module.kms.arn` with KP1 and KP2. |
| `security/iam/role` | Child | The instance role; policies only through `instance_profile`. The deployer needs `iam:PassRole` for the profile. |
| `storage/backup` | Child | Vault, plan and selection. |
| `observability/cloudwatch/alarm` | Child | The four alarms; the SNS topic owner (`integration/sns`) writes the topic policy and key statement for CloudWatch. |
| `management/auto-scaling` | Consumer | `autoscaling_group_name` for `aws_autoscaling_policy` and `aws_autoscaling_schedule` (not built yet). Because `desired_capacity` defaults to `null`, policies own capacity without drift. |
| SSM Session Manager | Access | Outbound HTTPS from the instances to the SSM endpoints (egress rule plus endpoints or NAT). |

Deployer permissions (not verified against the Service Authorization Reference):
`autoscaling:CreateAutoScalingGroup`, `UpdateAutoScalingGroup`, `DeleteAutoScalingGroup`,
`Describe*`; `ec2:CreateLaunchTemplate`, `CreateLaunchTemplateVersion`, `DeleteLaunchTemplate`,
`Describe*`, `RunInstances` (Auto Scaling checks it for the caller), `CreateTags`, security group
actions; `iam:CreateInstanceProfile`, `AddRoleToInstanceProfile`, `PassRole`, role actions;
`ssm:GetParameter` for the AMI parameter; `kms:DescribeKey`;
`elasticloadbalancing:DescribeTargetGroups`.

## Plan-time validation

Every rule below fails at plan with the values given and the allowed values; each has a negative
run in `tests/unit.tftest.hcl`. Data-source checks run at apply when their inputs come from a
resource created in the same apply.

| # | Rule | Where |
| --- | --- | --- |
| V1 | Rendered name at most 100 characters | `var.name` |
| V2 | Key: ARN or key ID, no alias; enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account, same partition and Region | `var.kms_key_arn`, `data.aws_kms_key.this` |
| V3 | `vpc-`, `subnet-` (non-empty, unique), `sg-` (unique) patterns | `var.network` |
| V4 | Every subnet in `network.vpc_id` | `data.aws_subnet.this` |
| V5 | Multi-AZ: at least 2 subnets in 2 AZs and `min_size >= 2`; single-AZ: one AZ | `var.ha`, group precondition |
| V6 | At least one security group; rules only on the module group | `var.security_group` |
| V7 | Rule protocol, exactly one source or destination, source formats, ports by protocol, port ranges (`from_port <= to_port` for TCP and UDP; ICMP type and code -1 to 255) | `var.security_group` |
| V8 | Exactly one of `image.id` and `image.ssm_parameter_name`; formats | `var.image` |
| V9 | AMI `available`, EBS root, no extra EBS mapping; each type supports the AMI architecture and an EBS root | `data.aws_ami.this`, `data.aws_ec2_instance_type.this` |
| V10 | SSM parameter type `String` | `data.aws_ssm_parameter.ami` |
| V11 | Instance types non-empty, unique, pattern; EBS encryption supported; `cpu_credits` value | `var.instance`, `data.aws_ec2_instance_type.this` |
| V12 | Volume types (root not HDD); IOPS only and in range for `io1` (required, 100 to 64,000), `io2` (required, 100 to 256,000), `gp3` (3,000 to 80,000); throughput only for `gp3`, 125 to 2,000; size per type (`st1`/`sc1` from 125 GiB) | `var.root_volume`, `var.data_volumes` |
| V13 | Data device names unique and not the AMI root device | `var.data_volumes`, `data.aws_ami.this` |
| V14 | User data at most 16,384 characters base64-encoded | `var.instance` |
| V15 | Hop limit 1 to 64; endpoint and instance tags `enabled` or `disabled` | `var.metadata` |
| V16 | `0 <= min_size <= max_size`, desired within | `var.group` |
| V17 | `max_instance_lifetime` null, 0, or 86400 to 31536000 | `var.group` |
| V18 | Termination policies from the provider list | `var.group` |
| V19 | Health check type `EC2` or `ELB`; grace period >= 0 | `var.group` |
| V20 | Target group ARN pattern, at most 50; same account, Region and partition | `var.target_group_arns`, group precondition |
| V21 | Target group in `network.vpc_id` | `data.aws_lb_target_group.this` |
| V22 | AZ distribution value; `reservations-then-balanced` needs reservations | `var.ha` |
| V23 | Reservation preference value; ids or resource groups, not both; formats; targets need `capacity-reservations-only` or `-first` | `var.capacity_reservation` |
| V24 | Healthy percentages (min 0 to 100, max 100 to 200, max minus min at most 100); checkpoints ascending ending in 100; `checkpoint_delay` 0 to 172800 s and only with `checkpoint_percentages`; protected and standby values | `var.instance_refresh` |
| V25 | Warm pool: no Spot share, `Stopped` or `Running`, `min_size >= 0` | `var.warm_pool` |
| V26 | Purchase numbers and strategies; Spot pools only with `lowest-price`; with a Spot share every type is Spot-capable | `var.purchase`, `data.aws_ec2_instance_type.this` |
| V27 | Service-linked role ARN form | `var.group` |
| V28 | Existing role: no policies, name not ARN, trust names EC2; path format | `var.instance_profile`, `data.aws_iam_role.existing` |
| V29 | Backup vault mode and ARN; retention >= 1; `cron(...)`; vault ARN formats | `var.backup` |
| V30 | Ingress from `/0` needs `allow_public_ingress` | `var.security_group` |
| V31 | Alarm keys; `GroupInServiceInstances` enabled when the AutoScaling alarms are on | `var.alarms` |
| V32 | Tags at most 46, no `aws:`, lengths; with backup, at most 50 tags per volume | `var.tags` |

Identity checks: `application` and `name` characters, `application` not starting with `sg-`,
`environment` value, `permissions_boundary_arn` format. Built in by construction: security groups
only on the interface, one interface, `traffic_source` only, `launch_template` or
`mixed_instances_policy` (never both), `vpc_zone_identifier` only, numbered template version.

## Known caveats and recreation risks

- **Renames replace the fleet.** The launch template, group and instance profile names are
  ForceNew: changing `application`, `environment` or `name` replaces them. The security group name
  is immutable too.
- **Every template change rolls the fleet.** A change creates a numbered version and starts an
  instance refresh (90 percent minimum healthy). For a group of one this replaces the instance with
  downtime; raise `max_healthy_percentage` to launch before terminating.
- **SSM AMI parameters move.** A new parameter value shows as a template change at the next plan;
  the template stores the resolved ID, so rollback stays possible.
- **AMIs with extra EBS mappings are rejected** until a sandbox confirms how the launch template
  root override treats them (spec OQ-12). Whether the root override re-encrypts an unencrypted AMI
  snapshot with the key is also confirmed only in the sandbox run.
- **Data volumes live and die with the instance.** `delete_on_termination = false` leaks volumes on
  scale in and refresh.
- **Warm pools** stop instances without waiting for user data to finish, and stopped instances still
  pay for EBS.
- **Scaling.** No scaling policy here. Until `management/auto-scaling` exists, the group runs at
  `desired_capacity` (or `min_size`).
- Failure modes: a disabled or deleted key stops launches and attachments (the plan check catches it
  on the next plan; EventBridge EBS events report it at run time); a missing service-linked role or
  key statement makes launches fail in the group activity history (`in_service_instances_low`
  alarms); a bad AMI fails the refresh and rolls back.

## Cost

Instances, EBS volumes (including stopped warm-pool instances), detailed monitoring (off by
default), CloudWatch alarms (off by default), AWS Backup storage for recovery points and any
cross-Region copy, and KMS requests from EBS.

## Quotas and limits

Not checked at plan (standard 08 section 8.6):

| Quota | Value | Source |
| --- | --- | --- |
| Launch templates per Region | 5,000 (adjustable) | [Launch template restrictions](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/launch-template-restrictions.html) |
| Versions per launch template | 10,000 | Same page |
| Auto Scaling groups per Region | 500 | [Auto Scaling quotas](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-quotas.html) |
| Target groups per Auto Scaling group | 50 (fixed; checked by V20) | Same page |
| Scaling policies per group, scheduled actions, lifecycle hooks | 50, 125, 50 | Same page |
| Security group rules per direction; groups per interface | 60; 5 (adjustable) | [VPC quotas](https://docs.aws.amazon.com/vpc/latest/userguide/amazon-vpc-limits.html) |
| Instance vCPU limits per Region | Account specific | Service Quotas console |

## AWS references

[Create an Auto Scaling group with a launch template](https://docs.aws.amazon.com/autoscaling/ec2/userguide/create-asg-launch-template.html),
[CreateAutoScalingGroup](https://docs.aws.amazon.com/autoscaling/ec2/APIReference/API_CreateAutoScalingGroup.html),
[RequestLaunchTemplateData](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_RequestLaunchTemplateData.html),
[LaunchTemplateEbsBlockDeviceRequest](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_LaunchTemplateEbsBlockDeviceRequest.html) (volume sizes, IOPS, gp3 throughput 125 to 2,000),
[Instance refresh](https://docs.aws.amazon.com/autoscaling/ec2/userguide/asg-instance-refresh.html),
[Rollback](https://docs.aws.amazon.com/autoscaling/ec2/userguide/instance-refresh-rollback.html),
[Warm pools](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-warm-pools.html),
[Capacity Reservations](https://docs.aws.amazon.com/autoscaling/ec2/userguide/use-ec2-capacity-reservations.html),
[Health checks](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-health-checks.html),
[Elastic Load Balancing](https://docs.aws.amazon.com/autoscaling/ec2/userguide/autoscaling-load-balancer.html),
[Service-linked roles](https://docs.aws.amazon.com/autoscaling/ec2/userguide/autoscaling-service-linked-role.html),
[Tagging](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-tagging.html),
[EBS volume types](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-volume-types.html),
[IAM roles for EC2](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/iam-roles-for-amazon-ec2.html),
[AmazonSSMManagedInstanceCore](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AmazonSSMManagedInstanceCore.html),
[AWS Backup feature availability](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html),
[Assigning resources to a backup plan](https://docs.aws.amazon.com/aws-backup/latest/devguide/assigning-resources.html),
[Launch template permissions](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-launch-template-permissions.html),
Well-Architected [reliability](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/welcome.html) and
[cost](https://docs.aws.amazon.com/wellarchitected/latest/cost-optimization-pillar/welcome.html) pillars.
