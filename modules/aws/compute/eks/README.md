# Amazon EKS Module

A Kubernetes cluster with everything that AWS runs for it: the control plane, groups of nodes, add-ons, rights for people and rights for apps.

With only the required inputs you get a private cluster with deletion protection, encrypted with your key, two to four nodes with Amazon Linux 2023, seven add-ons, and a role for the Cluster Autoscaler. Only the people in `access` can use it.

### Architecture & Managed Resources

```mermaid
flowchart LR
  key[security/kms] -->|kms_key_arn| cluster["aws_eks_cluster.this"]
  vpc[network/vpc] -->|subnet_ids| cluster
  people[access] --> entry["aws_eks_access_entry.this[label]"] --> cluster
  cluster --> first["aws_eks_addon.first: network, Pod Identity"] --> nodes["aws_eks_node_group.this[name]"]
  template["aws_launch_template.node[name]"] --> nodes
  nodes --> main["aws_eks_addon.main: DNS, disks, others"] --> last["aws_eks_addon.last: need cert-manager"]
  roles["module.addon_role[name]"] --> first
  roles --> main
  apps[apps] --> association["aws_eks_pod_identity_association.app[label]"] --> cluster
  cluster -->|id, endpoint| pipeline[Your pipeline or Argo CD]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_eks_cluster.this`, `module.cluster_role`, `terraform_data.fixed` | Always | The inputs below |
| `aws_vpc_security_group_ingress_rule.api_cidr["<label>"]`, `.api_group["<label>"]` | Off | `api` |
| `aws_eks_access_entry.this["<label>"]`, `aws_eks_access_policy_association.this["<label>/<permission>"]` | One per entry | `access` |
| `aws_eks_node_group.this["<name>"]`, `aws_launch_template.node["<name>"]` | One per entry | `node_groups` |
| `module.node_role` ([`security/iam/role`](../../security/iam/role/README.md)) | Unless `node_role.arn` is set | `node_role`, `session_manager` |
| `aws_eks_addon.first`, `.main`, `.last` | Seven by default | `addons` |
| `module.addon_role["<name>"]` | Only for add-ons that need rights | `addons` |
| `aws_eks_pod_identity_association.app["<label>"]`, `module.app_role["<label>"]` | Off | `apps` |
| `aws_eks_pod_identity_association.autoscaler`, `module.autoscaler_role` | On | `cluster_autoscaler` |
| `aws_eks_fargate_profile.this["<name>"]`, `module.fargate_role` | Off | `fargate_profiles` |
| `aws_eks_capability.this["<name>"]`, `aws_iam_role.capability["<name>"]`, its policies | Off | `capabilities` |
| `aws_eks_identity_provider_config.this` | Off | `oidc_provider` |
| `module.log_group` ([`observability/cloudwatch/log-group`](../../observability/cloudwatch/log-group/README.md)) | Off | `logs` |
| `aws_backup_selection.this` | Off | `backup` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |
| `aws_cloudwatch_event_rule.alert["<label>"]`, `aws_cloudwatch_event_target.alert["<label>"]` | Off | `alerts` |
| `terraform_data.region` | Always | Keeps the names of the roles |

#### What your pipeline does

This module makes AWS resources and nothing inside Kubernetes. Install these yourself, with Argo CD or a pipeline:

| Install | You need from here |
| --- | --- |
| Cluster Autoscaler, with the service account `cluster-autoscaler` in `kube-system` and `autoDiscovery.clusterName` | `id`. Its role is ready |
| An ingress, such as the AWS Load Balancer Controller | An entry in `apps` with its policy |
| A `StorageClass` for the disk add-on, because the cluster has none | See [Disks for pods](#disks-for-pods) |
| Your apps | `id`, `endpoint`, `certificate_authority` |

**The API is private.** Your pipeline and your team need a way into the VPC, such as `network/client-vpn`, and their range in `api.from_cidrs`.

#### Who may use the cluster

| `permissions` | May |
| --- | --- |
| `cluster_admin` | Everything |
| `admin` | Nearly everything in the namespaces, also RBAC |
| `edit` | Change apps and read secrets |
| `view` | Look, without secrets |
| `admin_view` | Look at everything, with secrets |

`{ edit = ["shop"], view = [] }` means: change apps in `shop`, and look at the whole cluster. For SSO take the ARN of the role that IAM Identity Center made in the account, `.../aws-reserved/sso.amazonaws.com/...`. Whoever runs Terraform gets no hidden admin rights: name yourself.

#### Add-ons

| Name | Default | Own role with these rights |
| --- | --- | --- |
| `vpc_cni` | On | Gives addresses to pods |
| `kube_proxy`, `coredns`, `snapshot_controller`, `node_monitoring` | On | None |
| `pod_identity_agent` | On, always | None. It gives the others their roles |
| `ebs` | On | Only disks of this cluster, your key and `kms_key_arns` |
| `s3` | Off | Only `buckets`: `{ arn, prefix, write = false, kms_key_arn }` |
| `efs` | Off | Only `file_system_arns` |
| `fsx` | Off | Only `file_system_arns`: find and grow. To let pods make new ones add `AmazonFSxFullAccess` with `managed_policy_arns` |
| `private_ca` | Off | Only `certificate_authority_arns`. Needs `cert_manager` |
| `cloudwatch` | Off | Sends metrics, logs and traces. **Costs by data** |
| `network_flow_monitor` | Off | Sends its data |
| `secrets_store` | Off | None. Each app reads only its `secret_arns` and `parameter_arns` |
| `adot` | Off | Only what you give it with `service_accounts` and `managed_policy_arns`. Needs `cert_manager` |
| `cert_manager`, `metrics_server`, `instance_store`, `guardduty`, `sriov_metrics` | Off | None |
| Any other, with its full name in EKS, such as `kube-state-metrics` | Off | Only what you give it |

- **Naming an add-on switches it on.** `{ enabled = false }` switches one off, and its role goes with it.
- **The rights are not on the nodes.** Each add-on has its own role, so an app on the same node cannot use them.
- Without `version` the add-on follows the default of AWS for your Kubernetes version, so a plan can show an update. Write an exact `version` to stop that.
- `configuration` is JSON. See the possible values: `aws eks describe-addon-configuration --addon-name <name> --addon-version <version>`.
- `guardduty`: leave it out when GuardDuty manages the agent by itself.
- A file system also needs a security group that lets the nodes in, and the policy of an EFS file system with `clients` must name the role in `addon_role_arns["efs"]`.
- **What the add-on `s3` can reach, every pod can reach** that mounts a volume with it. For different rights use an entry in `apps` and the setting `authenticationSource: pod` of the volume.

#### Disks for pods

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: gp3
  annotations:
    storageclass.kubernetes.io/is-default-class: "true"
provisioner: ebs.csi.aws.com
volumeBindingMode: WaitForFirstConsumer
parameters:
  type: gp3
  encrypted: "true"
  kmsKeyId: <ARN of your key>
```

A disk of another cluster or one that you made by hand works only with the tag `ebs.csi.aws.com/cluster-name = <id>`.

#### Rights for apps

```hcl
apps = {
  checkout = {
    namespace       = "shop"
    service_account = "checkout"
    inline_policies = { queue = module.orders.consumer_policy_json }
    secret_arns     = [module.payment_key.arn]
  }
}
```

Pods with this service account get the role, and no other pod does. Pod Identity works on Linux nodes only: not on Fargate and not on Windows. There take `oidc_issuer_url` and `security/iam/identity-provider`.

#### Node groups

| You want | Do |
| --- | --- |
| Another size of server later | One entry in `instance_types`: the nodes change step by step |
| Cheap nodes | `spot = true` with several types of the same size |
| GPU nodes | `ami_type = "AL2023_x86_64_NVIDIA"` and a GPU type |
| Bottlerocket or Windows | `ami_type`, such as `BOTTLEROCKET_ARM_64` or `WINDOWS_CORE_2025_x86_64` |
| Always the newest patches | `newest_image = true`. Each new image replaces the nodes step by step at the next apply |
| Only some pods on them | `labels` and `taints` |
| Apps with disks | One group for each zone, with one subnet each, because a disk cannot change its zone |

**`disk` and `metadata` can be weaker for one group** when an app needs it: `disk.encryption = "off"`, `metadata.imdsv2_only = false`. With `hop_limit = 2` every pod on the node can use the rights of the node.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | An ARN of that account in `access`, and a network connection. For an app that needs another account: `apps[*].target_role_arn` |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key and subnets of that Region |
| Copy it to other Regions | Not supported by AWS. Make a second cluster, and copy the backups with `copy_to` of `storage/backup` |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Things inside Kubernetes, such as a `StorageClass` or a namespace | Argo CD, `kubectl` or Helm | Not with Terraform: a broken chart would stop changes to the cluster |

Not covered: Auto Mode, Outposts and nodes in your own data center, as decided; Karpenter, because it makes nodes outside these groups.

### Security & Compliance Guardrails

- The API is reachable only from inside. `api.public` opens it, and only for `public_cidrs`.
- Pods cannot reach the metadata of a node, so they cannot take its rights. Tools that ask it for the Region or the VPC need these as settings, such as `region` and `vpcId` of the AWS Load Balancer Controller.
- The role of the autoscaler may change only the node groups of this cluster.
- The nodes have no SSH key. Log in with Session Manager.
- The scanner `trivy` reports `AWS-0038` (no control plane logs), and the code skips it: logs are off by default in every module. Turn them on with `logs`.
- It also reports `AWS-0039` (no encryption), which the code skips: the scanner reads the module without a key, and the module itself refuses that. With `aws_key`, EKS encrypts the same data with a key of AWS.

#### Key policy

For a cluster with your key and node groups, the key must allow the Auto Scaling role of AWS, or no node starts:

```hcl
key_user_arns   = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
grant_user_arns = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
```

In a new account make this role first: `aws iam create-service-linked-role --aws-service-name autoscaling.amazonaws.com`. With `logs` the key must also allow CloudWatch Logs, see the complete example. **Never delete the key:** the cluster would be broken forever.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | On. Node groups have none in AWS. |
| Backup | Off. `backup` adds the cluster to a plan of `storage/backup`. |
| Encryption | All Kubernetes data, disks of the nodes and logs, with your key by default. `encryption = "aws_key"` uses keys of AWS. |
| Encryption in transit | The API takes only TLS. Traffic between pods is up to your apps. |
| Logging | Off, 3 days. See `logs`. |
| Alarms | Off. See [Alarms](#alarms) and [Alerts](#alerts). |
| IAM | One role each for the cluster, the nodes, every add-on that needs rights, every app and the autoscaler. |
| Public access | None. `api.public` with `public_cidrs` opens the API. |
| High availability | The control plane and the nodes are in at least two zones. |
| Secrets | None in the state, and none is created. |
| Cost | See [Cost](#cost). |

#### Cost

| You pay for | How |
| --- | --- |
| The cluster | Each hour, [prices](https://aws.amazon.com/eks/pricing/). **Six times as much in extended support**, which is off |
| Nodes and their disks | As for EC2 |
| `control_plane.tier` above `standard` | Much more each hour, also without load |
| `fargate_profiles` | CPU and memory of each pod |
| `capabilities` | Each hour, and by what they manage |
| `logs` and the add-on `cloudwatch` | By data. `audit` writes the most |

#### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `api_errors` | Errors in 3 of 5 minutes | Look at the logs `api` and `audit`, often a webhook |
| `api_throttled` | Refused requests in 3 of 5 minutes | Find the client in the log `audit` |
| `scheduler_errors` | Errors in 3 of 5 minutes | Look at the log `scheduler` |
| `waiting_pods` | Pods without room for 5 minutes | Look at `max_size` and the autoscaler |
| `database_size` | 75 percent of the limit | Delete old objects |

The metrics are free. That their dimension is `ClusterName` is not confirmed without a run in AWS.

#### Alerts

| Event | When |
| --- | --- |
| `update_started`, `update_succeeded`, `update_failed` | A change that you started |
| `aws_update_started`, `aws_update_succeeded`, `aws_update_failed` | A change that AWS started, such as an upgrade at the end of the support |

Without `events` you get the two that failed.

#### Lifecycle and Recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name`, `ip_family`, `service_cidr`, `encryption`, `kms_key_arn` | **The plan stops**, because AWS would make a new, empty cluster |
| `kubernetes_version` | The control plane first, then the network add-ons, the nodes and the other add-ons. One version at a time |
| One entry in `instance_types`, `disk`, `metadata`, `user_data` | New nodes step by step |
| `ami_type`, `spot`, `subnet_ids`, or a change of several `instance_types` of a group | AWS deletes the group and makes it again. **Add a new group first, move the pods, then remove the old one** |
| Removing a group | Its pods move to other nodes if there is room |
| Removing an add-on | Its software and its role go. Pods that use it stop working |

- `desired_size` counts only at the start, because the autoscaler changes it.
- **At the end of the standard support** AWS upgrades the cluster by itself, and then the plan stops until you raise `kubernetes_version` too. Look at the [calendar](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html).
- Before an upgrade look at the upgrade insights of the cluster in the EKS console.
- **Do not set `depends_on` on the module.** Terraform would read versions and zones only during the apply.
- This module replaces `compute/eks/cluster` and `compute/eks/node_group`. A cluster of the old modules cannot move here without being made again.

#### If something fails

| You see | Reason | Do |
| --- | --- | --- |
| `NodeCreationFailure: Instances failed to join` | The nodes cannot reach the API or the images | A NAT gateway, or the endpoints `ec2`, `ecr.api`, `ecr.dkr`, `s3`, `sts`, `eks`, `eks-auth` |
| Nodes end at once with `Client.InternalError` | The key does not allow the Auto Scaling role | [Key policy](#key-policy) |
| An add-on stays `DEGRADED` | No node has room for it, or a taint keeps it away | One group without taints |
| `kubectl` times out | You are not in the network | `api.from_cidrs` |
| `kubectl` says `Unauthorized` | Your role is not in `access` | Add it. Check with `aws sts get-caller-identity` |
| An app gets `AccessDenied` | Wrong namespace or service account, or the pod is older than the entry | Compare with `apps`, and restart the pod |
| A node group update stops with `PodEvictionFailure` | A pod disruption budget lets no pod go | Fix the budget, or `force_update = true` |

Quotas: 100 clusters for each Region, 30 node groups for each cluster, 450 nodes for each group. [All of them](https://docs.aws.amazon.com/eks/latest/userguide/service-quotas.html) can be raised.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "main"
  kubernetes_version = "1.36"
  subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  access = {
    admins = {
      principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
      permissions   = { cluster_admin = [] }
    }
  }

  node_groups = { main = { instance_types = ["m7g.large"] } }
}
```

### Complete Production Example

A cluster with two node groups, one of them cheap and for batch work, rights for two teams and a pipeline, a bucket and a file system for pods, one app that reads a secret, Fargate for reports, backup, logs, alarms and messages.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cluster"

  key_user_arns   = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
  grant_user_arns = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }

  service_principals = {
    logs = {
      service            = "logs.eu-west-1.amazonaws.com"
      actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      encryption_context = { "aws:logs:arn" = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/eks/shop-prod-main/cluster" }
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-cluster" }
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cluster"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    public = {
      type        = "public"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24" }
    }
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.16.0/20", "eu-west-1b" = "10.0.32.0/20" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cluster"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "uploads" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "uploads"
  kms_key_arn = module.kms.arn
}

module "files_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  vpc_id      = module.vpc.id
  ingress     = { nodes = { cidr_ipv4 = "10.0.0.0/16", from_port = 2049, to_port = 2049, description = "NFS from the nodes" } }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "files"
  kms_key_arn        = module.kms.arn
  subnets            = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids = [module.files_security_group.id]
}

module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cluster"
  kms_key_arn = module.kms.arn

  plans = { daily = { resources = { tags = { Backup = "daily" } } } }
}

module "cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  tags        = { Team = "platform" }

  kubernetes_version = "1.36"
  subnet_ids         = module.vpc.subnet_ids["private"]
  kms_key_arn        = module.kms.arn
  zonal_shift        = true
  control_plane      = { pack_nodes = true }

  api  = { from_cidrs = { vpn = "10.200.0.0/16" } }
  logs = { create = true, types = ["audit", "authenticator"], retention_in_days = 30 }

  access = {
    admins = {
      principal_arn = "arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/eu-west-1/AWSReservedSSO_PlatformAdmin_0123456789abcdef"
      permissions   = { cluster_admin = [] }
    }
    shop_team = {
      principal_arn = "arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/eu-west-1/AWSReservedSSO_ShopTeam_0123456789abcdef"
      permissions   = { edit = ["shop"], view = [] }
    }
    pipeline = {
      principal_arn = "arn:aws:iam::111122223333:role/shop-pipeline"
      permissions   = { cluster_admin = [] }
    }
  }

  node_groups = {
    main = {
      instance_types = ["m7g.large"]
      min_size       = 2
      max_size       = 6
      newest_image   = true
    }
    batch = {
      instance_types = ["m7g.xlarge", "m8g.xlarge", "m6g.xlarge"]
      spot           = true
      min_size       = 0
      max_size       = 20
      labels         = { work = "batch" }
      taints         = [{ key = "work", value = "batch", effect = "NO_SCHEDULE" }]
      disk           = { size = 100, throughput = 250 }
    }
  }

  addons = {
    s3 = {
      buckets = { uploads = { arn = module.uploads.arn, prefix = "app/", write = true, kms_key_arn = module.kms.arn } }
    }
    efs            = { file_system_arns = [module.files.arn] }
    secrets_store  = {}
    metrics_server = {}
    coredns        = { configuration = jsonencode({ replicaCount = 3 }) }
  }

  apps = {
    checkout = {
      namespace       = "shop"
      service_account = "checkout"
      secret_arns     = ["arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-checkout-AbCdEf"]
      kms_key_arns    = [module.kms.arn]
    }
  }

  fargate_profiles = { reports = { selectors = [{ namespace = "reports" }] } }

  backup = { plan_id = module.backup.plan_ids["daily"], role_arn = module.backup.role_arn }
  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { api_errors = 10 } }
  alerts = { cluster = { sns_topic_arn = module.alerts.arn } }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `kubernetes_version` | Such as `1.36`. | `string` | `**Required**` | Yes |
| `extended_support` | Stay on an old version for a much higher price. | `bool` | `false` | No |
| `subnet_ids` | Private subnets in two zones or more. | `list(string)` | `**Required**` | Yes |
| `security_group_ids` | Up to 4 more groups for the control plane. | `list(string)` | `[]` | No |
| `ip_family` | `ipv4` or `ipv6`. Cannot change. | `string` | `"ipv4"` | No |
| `service_cidr` | Range of the Kubernetes services. Cannot change. | `string` | `null` | No |
| `api` | `{ from_cidrs = {}, from_security_groups = {}, public = false, public_cidrs = [] }`. | `object({...})` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. Cannot change. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Cannot change. | `string` | `null` | With `customer_key` |
| `deletion_protection` | AWS refuses to delete the cluster. | `bool` | `true` | No |
| `zonal_shift` | Lets `network/arc` move traffic out of a zone. | `bool` | `false` | No |
| `control_plane` | `{ tier = "standard", event_ttl, node_ports = { from, to }, finished_pods, pack_nodes = false }`. | `object({...})` | `{}` | No |
| `logs` | `{ create = false, types, retention_in_days = 3 }`. | `object({...})` | `{}` | No |
| `access` | Label to `{ principal_arn, permissions = {}, kubernetes_groups = [], user_name }`. | `map(object({...}))` | `**Required**` | Yes |
| `oidc_provider` | `{ name, issuer_url, client_id, username_claim, username_prefix, groups_claim, groups_prefix, required_claims }`. | `object({...})` | `null` | No |
| `node_groups` | Name to `{ instance_types, subnet_ids, spot = false, min_size = 2, max_size = 4, desired_size, ami_type, image_id, newest_image = false, release_version, user_data, labels, taints, security_group_ids, key_name, detailed_monitoring = false, disk = { size = 50, type = "gp3", iops, throughput, encryption, kms_key_arn, device_name }, metadata = { imdsv2_only = true, hop_limit = 1 }, update_percent = 33, force_update = false, repair = true, warm_pool = { state = "STOPPED", min_size = 0, max_prepared, reuse = false } }`. | `map(object({...}))` | `**Required**` | Yes |
| `node_role` | `{ arn, managed_policy_arns = [] }`. | `object({...})` | `null` | No |
| `session_manager` | Login to the nodes with Session Manager. | `bool` | `true` | No |
| `addons` | Name to `{ enabled = true, version, configuration, buckets, file_system_arns, certificate_authority_arns, kms_key_arns, service_accounts, managed_policy_arns, inline_policies }`. | `map(object({...}))` | `{}` | No |
| `apps` | Label to `{ namespace, service_account, managed_policy_arns, inline_policies, secret_arns, parameter_arns, kms_key_arns, role = { arn }, target_role_arn }`. | `map(object({...}))` | `{}` | No |
| `cluster_autoscaler` | `{ namespace = "kube-system", service_account = "cluster-autoscaler" }`. Null makes no role. | `object({...})` | `{}` | No |
| `fargate_profiles` | Name to `{ selectors = [{ namespace, labels }], subnet_ids }`. | `map(object({...}))` | `{}` | No |
| `capabilities` | `{ argocd = { identity_center_arn, identity_center_region, namespace, admins, editors, viewers, vpc_endpoint_ids, managed_policy_arns, inline_policies }, ack = { managed_policy_arns, inline_policies }, kro = {} }`. `admins`, `editors` and `viewers` are `{ groups, users }`. | `object({...})` | `{}` | No |
| `permissions_boundary_arn` | Boundary of the roles. | `string` | `null` | No |
| `backup` | `{ plan_id, role_arn }`. | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the cluster, for `kubectl`, a pipeline and other modules. | No |
| `arn` | ARN of the cluster, for `network/arc`. | No |
| `endpoint` | Address of the Kubernetes API, for the Kubernetes and Helm providers. | No |
| `certificate_authority` | Certificate of the API in base64, for the same. | No |
| `cluster_security_group_id` | Group of the nodes and pods, for rules of databases and file systems. | No |
| `oidc_issuer_url` | Issuer, for `security/iam/identity-provider`. | No |
| `node_role_arn` | Role of the nodes, for repositories in other accounts. | No |
| `app_role_arns` | App to role, for policies of buckets, queues and keys. | No |
| `addon_role_arns` | Add-on to role, for policies of buckets, file systems and keys. | No |
| `autoscaling_group_names` | Node group to its Auto Scaling group, for own alarms. | No |
| `argocd_url` | Page of Argo CD. Null without it. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |
