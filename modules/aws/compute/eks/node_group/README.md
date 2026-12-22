# AWS EKS Node Group Module

Provisions one EKS managed node group (`aws_eks_node_group`) with the launch template it needs for an
encrypted root volume and IMDSv2, its node IAM role, and optional CloudWatch alarms. The node group
joins an existing cluster, created with `compute/eks/cluster`, and is attached to the cluster's VPC
subnets. Nodes run the managed AMI that `compute.ami_type` selects. EKS updates them through rolling
replacements.

Source of truth for the design: `docs/superpowers/specs/aws/compute-eks.md` (section `node_group`).
Provider: `hashicorp/aws` 6.75.0. Terraform `>= 1.17.0`. Best-practice reference:
[EKS security best practices](https://docs.aws.amazon.com/eks/latest/best-practices/security.html).

### Architecture & Managed Resources

| Resource | Owned | Notes |
| --- | --- | --- |
| `aws_eks_node_group.this` | yes | One node group. `desired_size` is ignored after creation (autoscaler owns it). |
| `aws_launch_template.this` | yes | Encrypted root volume, IMDSv2 required, tags on instances and volumes. No image, instance type, subnet or instance profile (EKS sets them). |
| `module.node_role` (`security/iam/role`) | yes | Trust `ec2.amazonaws.com`. Policies: `AmazonEKSWorkerNodePolicy`, `AmazonEC2ContainerRegistryReadOnly`, and `AmazonEKS_CNI_Policy` when `node_role.cni_policy` is true. |
| `module.alarms` (`observability/cloudwatch/alarm`) | yes | Off by default. |
| Cluster, VPC, subnets, KMS key | no | Inputs. The cluster comes from `compute/eks/cluster`. |

Dependent resources: the Auto Scaling group that EKS creates for the node group (its name is read
back and used for the alarms). Its service-linked role `AWSServiceRoleForAutoScaling` must be able to
use the KMS key (see the caller key policy below).

Ownership and lifecycle: the node group owns its launch template and node role. Deleting the node
group drains the nodes. A rolling update replaces nodes and respects `update`.

#### Security and encryption

- The root volume is encrypted with `kms_key_arn` (ARN only; enabled, customer managed, symmetric,
  same account, Region and partition). Checked inline in `data.tf`, standard 3.3.
- IMDSv2 is required (`http_tokens = "required"`), hop limit defaults to 1. Pods cannot reach IMDS
  with the default hop limit. Set `metadata.hop_limit = 2` only when pods need IMDS with IMDSv2.
- Nodes use the cluster's primary security group, because the launch template does not set
  `vpc_security_group_ids` (EKS applies the cluster security group when it is empty). The module does
  not manage security group rules.
- No secret in `compute.user_data`. The user data is stored in the launch template and is readable by
  anyone with `ec2:DescribeLaunchTemplateVersions`.
- The node role is generated from the module's fixed policy list. The only optional policy is the
  VPC CNI policy. `permissions_boundary_arn` applies to the node role.

#### Caller key policy statements

The module does not change the key policy. Build these statements with `security/kms` (or your own
key policy) for the key you pass as `kms_key_arn`:

| For | Principal | Actions | Condition |
| --- | --- | --- | --- |
| Root volume EBS encryption | `arn:<partition>:iam::<account>:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey` | none (EBS key page) |
| Root volume EBS encryption, grant | same role | `kms:CreateGrant` | `kms:GrantIsForAWSResource = true` |

The Auto Scaling service-linked role may not exist on the first apply. Create it once (or wait for
the first apply to create it) and retry the apply if it fails with an invalid principal error
(standard 05, IAM eventual consistency).

### Security & Compliance Guardrails

- Encryption at rest: every root volume with `kms_key_arn` (standard 3.3).
- IMDSv2 required on every node; hop limit 1 by default.
- No public endpoint or network rule is created by this module.
- Alarms are off by default (standard 3.1). When on, each alarm action goes to `alarms.sns_topic_arn`.
- Node repair is on by default (`repair.enabled`). Repair is rejected for Windows AMIs.

#### Plan-time validation

- AL2 AMI types are rejected (AWS stopped publishing AL2 AMIs on 2025-11-26). Allowed: AL2023 and
  Bottlerocket (x86_64 and ARM_64), and Windows Server 2019, 2022 and 2025 (Core and Full).
- `scaling`: `0 <= min_size <= desired_size <= max_size`, `max_size` at most 100.
- `ha.multi_az` needs subnets in at least two Availability Zones and `min_size` of at least 2
  (checked as a precondition on the node group, because AZs come from the subnet lookup).
- `instance_types` 1 to 20, `labels` at most 50, `taints` at most 50 with effect `NO_SCHEDULE`,
  `NO_EXECUTE` or `PREFER_NO_SCHEDULE`.
- `repair.enabled` with a Windows AMI is rejected.
- Subnets are looked up by ID, must be unique, and each needs at least 6 free IP addresses.

#### Ordering and retries

- Create the cluster first (`compute/eks/cluster`), then pass `cluster_name = module.cluster.name`.
- The node role and its policy attachments are created before the node group (`depends_on`).
- The EKS and Auto Scaling service-linked roles can be absent on the first apply. Retry on
  "invalid principal" errors.

#### Alarms

Off by default. Set `alarms.create = true` to create them. Metrics are in the `AWS/AutoScaling`
namespace, dimension `AutoScalingGroupName` (the group EKS creates for this node group).

| Key | Metric | Fires when |
| --- | --- | --- |
| `in_service_below_min` | `GroupInServiceInstances` (Average) | Below `scaling.min_size` for 5 of 5 minutes. Default threshold is `min_size`. |
| `at_max_size` | `GroupInServiceInstances` (Maximum) | At or above `scaling.max_size` for 3 of 3 minutes. Disable it when min equals max. |
| `capacity_shortfall` | metric math: `GroupDesiredCapacity - GroupInServiceInstances` | At least 1 for 5 of 5 minutes. |

`alarms.disabled` takes keys from the table. `alarms.thresholds` overrides a default by key. Unknown
keys fail validation.

### Requirements & Providers

<!-- Generated from versions.tf. -->

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (hashicorp/aws) | >= 6.75.0 |

### Usage Examples

Both examples use the external `git::` source and must pin a stable release tag in place of
`<version>`.

#### Minimal Working Example

See `examples/minimal/main.tf`. The required inputs are `application`, `environment`, `name`,
`cluster_name`, `kms_key_arn` and `network.subnet_ids`.

#### Complete Production Example

See `examples/complete/main.tf`: three subnets, general instance types, taints, labels,
a 20 percent rolling update limit, a 100 GiB root volume, `hop_limit = 2`, alarms with an SNS topic
and tags.

### Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the node group name. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the node group name (1 to 63 characters rendered). | `string` | **Required** | Yes |
| `cluster_name` | Name of the cluster this node group joins. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN of the customer managed KMS key for root volumes. | `string` | **Required** | Yes |
| `network` | `{ subnet_ids = list(string) }`. Subnets for the nodes. | `object({ subnet_ids = list(string) })` | **Required** | Yes |
| `tags` | Extra tags, at most 46. Governance tags win. | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | Permissions boundary for the node role. | `string` | `null` | No |
| `kubernetes_version` | Node Kubernetes version (`"1.33"`). `null` follows the cluster. | `string` | `null` | No |
| `compute` | `ami_type`, `capacity_type`, `instance_types`, `labels`, `taints`, `user_data`. | `object({...})` | `{}` (AL2023 x86_64, ON_DEMAND, `t3.medium`) | No |
| `scaling` | `min_size`, `max_size`, `desired_size`. | `object({...})` | `{ min_size = 2, max_size = 4 }` | No |
| `update` | `max_unavailable` (default 1) or `max_unavailable_percentage`. | `object({...})` | `{ max_unavailable = 1 }` | No |
| `storage` | `root_device_name` (`/dev/xvda` or `/dev/sda1`), `root_volume_size` (50), `root_volume_type` (`gp3`). | `object({...})` | `{}` | No |
| `metadata` | `hop_limit` (1). IMDSv2 is always required. | `object({...})` | `{}` | No |
| `repair` | `enabled` (true). Rejected with Windows AMIs. | `object({...})` | `{}` | No |
| `node_role` | `cni_policy` (true). | `object({...})` | `{}` | No |
| `ha` | `multi_az` (true). | `object({...})` | `{}` | No |
| `alarms` | `create`, `sns_topic_arn`, `disabled`, `thresholds`. | `object({...})` | `{}` (off) | No |

### Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | `<cluster>:<node group>`. | No |
| `arn` | Node group ARN. | No |
| `name` | Node group name. | No |
| `kms_key_arn` | KMS key ARN read back from the lookup. | No |
| `role_arn` | Node IAM role ARN. | No |
| `autoscaling_group_name` | Auto Scaling group that EKS created. | No |
| `launch_template_id` | Launch template ID. | No |
| `launch_template_latest_version` | Latest launch template version. | No |
| `alarm_arns` | Map of alarm key to ARN (empty when alarms are off). | No |

### Ownership and lifecycle

- Replaced on change (ForceNew in the provider): `name`, `cluster_name`, `network.subnet_ids`,
  `compute.ami_type`, `compute.capacity_type`, `compute.instance_types`.
- `kms_key_arn` replaces the launch template. The node group then moves to the new template version and
  rolls its nodes (it is not replaced).
- `scaling.desired_size` changes after creation are ignored; use `min_size` and `max_size`.
- Raising `min_size` above the stored desired size can be rejected by EKS; set `desired_size` first.

### Known caveats

- Warm pools are not in this module. The spec allows them; they are deferred.
- Only one root volume is encrypted by this module. The spec's `storage.volumes` map (extra data
  volumes) is deferred. Every volume the module creates is encrypted.
- `root_device_name` is `/dev/xvda` or `/dev/sda1`. The device name for each AMI type (including
  Bottlerocket) is not verified in the sandbox; a mismatch leaves the root volume unencrypted in the
  launch template, so check it with a plan before use.
- The statement that nodes use the cluster security group when the launch template sets none is taken
  from the EKS documentation; the module does not verify it.
- Node-subnet placement in the cluster's VPC (spec N10) is not checked, because reading the cluster
  at plan time fails on the first apply. Check it in your stack.
- `ha.multi_az = true` with `scaling.min_size` below 2 is a plan error, so set `ha.multi_az = false` for a single-AZ node group.

### Quotas and failure modes

- Node count per group is capped by `scaling.max_size` (100) and by the EC2 instance quota in the
  account (Service Quotas, EC2 standard vCPU limit).
- If EC2 has no capacity for the instance types, the node group stays in `CREATE_FAILED` or the
  `capacity_shortfall` alarm fires. Add instance types.

### AWS references

- [Managed node groups](https://docs.aws.amazon.com/eks/latest/userguide/managed-node-groups.html)
- [Launch template support](https://docs.aws.amazon.com/eks/latest/userguide/launch-templates.html)
- [EBS encryption key requirements](https://docs.aws.amazon.com/eks/latest/userguide/create-managed-node-group.html)
- [Node repair](https://docs.aws.amazon.com/eks/latest/userguide/node-health.html)
- [Auto Scaling group metrics](https://docs.aws.amazon.com/autoscaling/ec2/userguide/monitoring-group-metrics.html)
- [Amazon EKS AMI types](https://docs.aws.amazon.com/eks/latest/userguide/eks-optimized-ami.html)
- [Quotas](https://docs.aws.amazon.com/eks/latest/userguide/service-quotas.html)
