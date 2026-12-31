# Amazon EKS Module

A Kubernetes cluster with everything that AWS runs for it: the control plane, groups of nodes, add-ons, rights for people and rights for apps.

With only the required inputs you get a private cluster with deletion protection, encrypted with your key, one node in each group, four at most, with Amazon Linux 2023 and a disk of 20 GiB, seven add-ons, and a role for the Cluster Autoscaler. Only the people in `access` can use it. When the one node fails, the apps on it stop until a new node runs. `node_groups[*].min_size = 2` or more turns high availability on.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each environment, for all its apps. Only when you need Kubernetes itself: `compute/ecs` is simpler and has no price for the cluster |
| Price while idle | The control plane by the hour, and the nodes. More by the hour for `capabilities`, a `control_plane.tier` above `standard`, `extended_support` and dedicated `placement.tenancy` of nodes |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `subnet_ids` | `network/vpc` `subnet_ids` | A private tier in two zones or more |
| `security_group_ids` | `network/security-group` `id` | More rules for the control plane |
| `api.from_security_groups` | `network/security-group` `id` | Who may reach the API, such as the VPN |
| `access[*].principal_arn` | `security/iam/role` `arn` | People and pipelines, with their rights |
| `addons[*].buckets[*].arn` | `storage/s3/standard` `arn` | Buckets for the S3 driver |
| `addons[*].buckets[*].kms_key_arn` | `security/kms` `arn` | Reads these encrypted files |
| `addons[*].file_system_arns` | `storage/efs` `arn` | Shared files for the EFS driver |
| `apps[*].inline_policies` | `database/dynamodb` `writer_policy_json`, `integration/sqs` `consumer_policy_json`, `storage/s3/standard` `writer_policy_json` | What an app may use. Any output that ends with `_policy_json` fits |
| `apps[*].secret_arns` | `security/secrets-manager` `arn` | Secrets that an app may read |
| `apps[*].kms_key_arns` | `security/kms` `arn` | Keys of these secrets |
| `backup.plan_id` | `storage/backup` `plan_ids` | Backups of the cluster and its volumes |
| `backup.role_arn` | `storage/backup` `role_arn` | The role for these backups |
| `apps[*].parameter_arns` | `security/ssm/parameter-store` `arns` | Settings that the app reads |
| `apps[*].target_role_arn` | `security/iam/role` `arn` | A role of another account |
| `kms_key_arn` | `security/kms` `arn` | Encrypts secrets, logs and the disks of nodes |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a failed update of the cluster |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `compute/batch` `eks_cluster.arn`, `observability/resilience-hub` `services[*].sources[*].eks.cluster_arn` |
| `oidc_issuer_url` | `security/iam/identity-provider` `oidc_providers[*].url` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `deletion_protection` | `false` | `true` | `true` | `true` |
| `zonal_shift` | `false` | `false` | `true` | `true` |
| `logs.create` | `true` | `true` | `true` | `true` |
| `logs.retention_in_days` | `3` | `14` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

`node_groups`: every environment starts with one node (`min_size = 1`), with `spot = true` in dev and uat only. Only `max_size` grows: 3 in dev and uat, 6 or more in preprod and prod. High availability only when somebody asks: `min_size = 2` or more, see [One node](#one-node).

`instance_types`: start with `["t4g.medium"]` in every environment, also in prod, the smallest ARM type with room for apps. `t4g.small` is the smallest on which the default add-ons fit, with no room for an app. **Images must be built for ARM64.** For Intel give an Intel type first, such as `t3.medium`: `ami_type = null` follows it. `disk.size` stays at the smallest of the image, 20 GiB, for Windows 50. Raise `kubernetes_version` in dev first, and in prod last.

## Architecture & Managed Resources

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
| `aws_vpc_security_group_ingress_rule.api_cidr["<label>"]`, `.api_group["<label>"]`, `.api_prefix_list["<label>"]` | Off | `api` |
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

### What your pipeline does

This module makes AWS resources and nothing inside Kubernetes. Install these yourself, with Argo CD or a pipeline:

| Install | You need from here |
| --- | --- |
| Cluster Autoscaler, with the service account `cluster-autoscaler` in `kube-system` and `autoDiscovery.clusterName` | `id`. Its role is ready |
| An ingress, such as the AWS Load Balancer Controller | An entry in `apps` with its policy |
| A `StorageClass` for the disk add-on, because the cluster has none | See [Disks for pods](#disks-for-pods) |
| Your apps | `id`, `endpoint`, `certificate_authority` |

**The API is private.** Your pipeline and your team need a way into the VPC, such as `network/client-vpn`, and their range in `api.from_cidrs`.

### Who may use the cluster

| `permissions` | May |
| --- | --- |
| `cluster_admin` | Everything |
| `admin` | Nearly everything in the namespaces, also RBAC |
| `edit` | Change apps and read secrets |
| `view` | Look, without secrets |
| `admin_view` | Look at everything, with secrets |

`{ edit = ["shop"], view = [] }` means: change apps in `shop`, and look at the whole cluster. For SSO take the ARN of the role that IAM Identity Center made in the account, `.../aws-reserved/sso.amazonaws.com/...`. Whoever runs Terraform gets no hidden admin rights: name yourself.

### Add-ons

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
| `cloudwatch` | Off | Sends metrics, logs and traces. **Costs by data**, and its log groups have no end date: set one by hand |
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

### Disks for pods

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

### Rights for apps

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

### Node groups

| You want | Do |
| --- | --- |
| Another size of server later | One entry in `instance_types`: the nodes change step by step |
| Cheap nodes | `spot = true` with several types of the same size |
| GPU nodes | `ami_type = "AL2023_x86_64_NVIDIA"` and a GPU type |
| Bottlerocket | `ami_type`, such as `BOTTLEROCKET_ARM_64` |
| Windows | `ami_type`, such as `WINDOWS_CORE_2025_x86_64`, one more group with Linux, and `addons = { vpc_cni = { configuration = jsonencode({ enableWindowsIpam = "true" }) } }`, or the pods get no address |
| A script on each node | `user_data`: MIME multi-part text for Amazon Linux, TOML for Bottlerocket. EKS refuses a plain script |
| New nodes that start faster | `warm_pool`, not with `spot` or `image_id`. With Bottlerocket no `HIBERNATED` and no `reuse`. Not confirmed: that `HIBERNATED` really keeps the memory, because the template has no setting for it |
| Always the newest patches | `newest_image = true`. Each new image replaces the nodes step by step at the next apply |
| Only some pods on them | `labels` and `taints` |
| Apps with disks | One group for each zone, with one subnet each, because a disk cannot change its zone |
| Rare servers, such as GPUs | `capacity_reservation` with the room that you reserved, `subnet_ids` in its zone, and `update_strategy = "MINIMAL"`, because no spare server is free for an update |
| Servers close together | `placement = { group_name }`, with one subnet |
| Large images that start fast | Bottlerocket and `disk.snapshot_id`: a snapshot of its second disk, with the images on it |
| Software that is paid by core | `cpu = { cores, threads_per_core = 1 }`, with one type |
| Virtual machines inside pods | `cpu = { nested_virtualization = true }`, on [these Intel types](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/amazon-ec2-nested-virtualization.html), such as `m7i`, `c8i` or `r8i-flex` |
| `t` types that never cost extra | `cpu_credits = "standard"` |
| Another reaction to broken nodes | `repair_settings`, see [Repair of nodes](#repair-of-nodes) |

### One node

`min_size = 1` is the default. It is cheap, and it is not highly available:

- **Room for pods.** The seven add-ons take 11 pods on one node: five run on every node, and CoreDNS, the disk driver and the snapshot controller run twice each, both times on the one node. The smallest type on which they fit is `t4g.small` (Intel: `t3.small`): it holds [11 pods](https://github.com/aws/amazon-vpc-cni-k8s/blob/master/misc/eni-max-pods.txt), exactly these, so **no app fits**. Take `t4g.medium` (17). Counted, not proven in AWS.
- **A failed node:** all apps stop until a new node runs. With subnets in several zones the new node may start in another zone, and a pod with a disk then waits for a node in its own zone, see "Apps with disks" above.
- **Updates** (version, image, type, disk): AWS [starts new nodes first](https://docs.aws.amazon.com/eks/latest/userguide/managed-node-update-behavior.html), for a while more than one and paid, then moves the pods and removes the old node. An app with one pod is down while that pod moves. A pod disruption budget that keeps one pod running stops the update with `PodEvictionFailure`, unless `force_update = true`.
- **With `update_strategy = "MINIMAL"`** the old node goes first: everything is down until the new one is ready.

`min_size = 2` or more keeps nodes in two zones. Give your apps two pods or more too.

**`disk` and `metadata` can be weaker for one group** when an app needs it: `disk.encryption = "off"`, `metadata.imdsv2_only = false`. With `hop_limit = 2` every pod on the node can use the rights of the node.

### Repair of nodes

AWS replaces a broken node after 10 to 30 minutes, and stops when more than 20 percent of a group with more than five nodes are broken. `repair_settings` changes that:

```hcl
repair_settings = {
  parallel_count     = 1
  stop_above_percent = 40
  rules              = [{ condition = "AcceleratedHardwareReady", reason = "NvidiaXID79Error", wait_minutes = 10, action = "Reboot" }]
}
```

`action` is `Replace`, `Reboot` or `NoAction`. `wait_minutes` must be 10 to 120, in steps of 10. The conditions and reasons are in the [list of AWS](https://docs.aws.amazon.com/eks/latest/userguide/node-health-nma.html).

### Way out of the control plane

Webhooks and the login with `oidc_provider` need a way from the control plane to their address. AWS gives one. With `control_plane.own_egress = true` this traffic goes through your subnets, such as to a firewall. Then the subnets need a route out, their network ACLs must allow it, and the VPC must use the DNS of AWS. **It cannot go back.** [More at AWS](https://docs.aws.amazon.com/eks/latest/userguide/control-plane-egress.html).

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | An ARN of that account in `access`, and a network connection. For an app that needs another account: `apps[*].target_role_arn` |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key and subnets of that Region |
| Copy it to other Regions | Not supported by AWS. Make a second cluster, and copy the backups with `copy_to` of `storage/backup` |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Things inside Kubernetes, such as a `StorageClass` or a namespace | Argo CD, `kubectl` or Helm | Not with Terraform: a broken chart would stop changes to the cluster |

### Not covered

| Left out | Reason |
| --- | --- |
| Auto Mode (`compute_config`, `storage_config`, `elastic_load_balancing`), Outposts (`outpost_config`), nodes in your own data center (`remote_network_config`) | As decided |
| Karpenter | It makes nodes outside these groups |
| `service_account_role_arn` of an add-on | Pod Identity gives the same rights without an IAM identity provider |
| `policy` of an app | It narrows a role that several apps share. Here each app has its own role |
| `remote_access`, `disk_size` of a node group | AWS does not allow them with a launch template. `disk.size` sets the size, and people log in with Session Manager |
| `node_group_name_prefix` | Names are fixed, so that you find a group again |
| `iam_instance_profile`, `instance_initiated_shutdown_behavior`, `hibernation_options`, `instance_requirements` of the launch template | EKS does not allow or support them in the template of a node group |
| `instance_market_options` | `spot` does it |
| `default_version` | The newest version is always the default |
| `network_interfaces`, `secondary_interfaces` | Only for special network cards, such as EFA for training on many servers. The groups in `security_group_ids` go on the normal card |
| `security_group_names` | IDs do it |
| `private_dns_name_options` | The setting of the subnet counts |
| `disable_api_stop`, `disable_api_termination` | EKS must be able to replace nodes, and the second one does not hold back Auto Scaling |
| `maintenance_options` | It only switches the recovery of AWS off |
| `ebs_optimized` | Always on for current types |
| `instance_metadata_tags` | AWS then allows no `/` in the names of tags, and tags of Kubernetes have one |
| `http_protocol_ipv6` | The IPv4 address of the metadata works on every node |
| `kernel_id`, `ram_disk_id`, `virtual_name`, `no_device` | For old kinds of images and for changing the disks of an image |
| `volume_initialization_rate` | Costs extra, and Terraform cannot take it away again |
| `host_id`, `host_resource_group_arn`, `affinity`, `partition_number`, `spread_domain`, `group_id`, `availability_zone` of the placement | Dedicated Hosts and single parts of a partition group are for servers that you place one by one. `group_name` and `subnet_ids` say the rest |
| `capacity_reservation_preference` | Naming a reservation is enough: nodes then use only that one |
| `amd_sev_snp` | Works only with a few older AMD types |
| `enclave_options`, `license_specification`, `network_performance_options` | Rare needs: Nitro Enclaves, licenses in AWS License Manager, and more bandwidth on some types |

## Security & Compliance Guardrails

- The API is reachable only from inside. `api.public` opens it, and only for `public_cidrs`.
- Pods cannot reach the metadata of a node, so they cannot take its rights. Tools that ask it for the Region or the VPC need these as settings, such as `region` and `vpcId` of the AWS Load Balancer Controller.
- The role of the autoscaler may change only the node groups of this cluster.
- The nodes have no SSH key. Log in with Session Manager.
- The scanner `trivy` reports `AWS-0038` (no control plane logs), and the code skips it: logs are off by default in every module. Turn them on with `logs`.
- It also reports `AWS-0039` (no encryption), which the code skips: the scanner reads the module without a key, and the module itself refuses that. With `aws_key`, EKS encrypts the same data with a key of AWS.

### Key policy

For a cluster with your key and node groups, the key must allow the Auto Scaling role of AWS, or no node starts:

```hcl
key_user_arns   = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
grant_user_arns = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
```

In a new account make this role first: `aws iam create-service-linked-role --aws-service-name autoscaling.amazonaws.com`. With `logs` the key must also allow CloudWatch Logs, see the complete example. **Never delete the key:** the cluster would be broken forever.

### Baseline features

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
| High availability | The control plane is in at least two zones. **The nodes are off:** one in each group. `min_size = 2` or more turns it on, see [One node](#one-node). |
| Secrets | None in the state, and none is created. |
| Cost | See [Cost](#cost). |

### Cost

| You pay for | How |
| --- | --- |
| The cluster | Each hour, [prices](https://aws.amazon.com/eks/pricing/). **Six times as much in extended support**, which is off |
| Nodes and their disks | As for EC2 |
| `control_plane.tier` above `standard` | Much more each hour, also without load |
| `fargate_profiles` | CPU and memory of each pod |
| `capabilities` | Each hour, and by what they manage |
| `logs` and the add-on `cloudwatch` | By data. `audit` writes the most |

### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `api_errors` | Errors in 3 of 5 minutes | Look at the logs `api` and `audit`, often a webhook |
| `api_throttled` | Refused requests in 3 of 5 minutes | Find the client in the log `audit` |
| `scheduler_errors` | Errors in 3 of 5 minutes | Look at the log `scheduler` |
| `waiting_pods` | Pods without room for 5 minutes | Look at `max_size` and the autoscaler |
| `database_size` | 75 percent of the limit | Delete old objects |

The metrics are free.

### Alerts

| Event | When |
| --- | --- |
| `update_started`, `update_succeeded`, `update_failed` | A change that you started |
| `aws_update_started`, `aws_update_succeeded`, `aws_update_failed` | A change that AWS started, such as an upgrade at the end of the support |

Without `events` you get the two that failed.

### Lifecycle and Recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name`, `ip_family`, `service_cidr`, `encryption`, `kms_key_arn` | **The plan stops**, because AWS would make a new, empty cluster |
| Taking away `event_ttl`, `node_ports`, `finished_pods`, `pod_scaling_interval` or `pack_nodes` of `control_plane`, or `update_strategy` of a group | **Nothing changes in AWS.** Write the value that you want in its place |
| `kubernetes_version` | The control plane first, then the network add-ons, the nodes and the other add-ons. One version at a time |
| One entry in `instance_types`, `disk`, `metadata`, `user_data` | New nodes step by step |
| Setting or taking away `image_id` of a group | The update fails. **Add a new group first, move the pods, then remove the old one** |
| `ami_type`, `spot`, `subnet_ids`, or a change of several `instance_types` of a group | AWS deletes the group and makes it again. **Add a new group first, move the pods, then remove the old one** |
| `control_plane.own_egress` from `true` to `false` | **The plan stops**, because AWS cannot go back |
| `namespace` of an add-on | AWS removes the add-on and makes it again |
| Removing a group | Its pods move to other nodes if there is room |
| Removing an add-on | Its software and its role go. Pods that use it stop working. With `preserve = true`, set one apply before, the software stays, without updates and without its role |

- `desired_size` counts only at the start, because the autoscaler changes it. So a `min_size` above the number of nodes that run now fails, see
  [below](#if-something-fails).
- To go back from a higher `control_plane.tier` to `standard`, first apply `finished_pods = 12500` and `pod_scaling_interval = "15s"`, if you had changed them, and take the second one away together with the tier. Not confirmed in AWS.
- **At the end of the standard support** AWS upgrades the cluster by itself, and then the plan stops until you raise `kubernetes_version` too. Look at the [calendar](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html).
- Before an upgrade look at the upgrade insights of the cluster in the EKS console.
- **Do not set `depends_on` on the module.** Terraform would read versions and zones only during the apply.
- This module replaces `compute/eks/cluster` and `compute/eks/node_group`. A cluster of the old modules cannot move here without being made again.

### If something fails

| You see | Reason | Do |
| --- | --- | --- |
| `NodeCreationFailure: Instances failed to join` | The nodes cannot reach the API or the images | A NAT gateway, or the endpoints `ec2`, `ecr.api`, `ecr.dkr`, `s3`, `sts`, `eks`, `eks-auth` |
| `Minimum capacity 3 can't be greater than desired size 2` | `min_size` is above the number of nodes that run now | First `aws eks update-nodegroup-config --cluster-name <id> --nodegroup-name <name> --scaling-config desiredSize=3`, then apply |
| Nodes end at once with `Client.InternalError` | The key does not allow the Auto Scaling role | [Key policy](#key-policy) |
| An add-on stays `DEGRADED` | No node has room for it, or a taint keeps it away | One group without taints |
| `kubectl` times out | You are not in the network | `api.from_cidrs` |
| `kubectl` says `Unauthorized` | Your role is not in `access` | Add it. Check with `aws sts get-caller-identity` |
| An app gets `PackedPolicyTooLarge` | Its policies and session tags are too large together | `session_tags = false` of the app |
| `kubernetes_version` is refused because of upgrade insights | AWS found something that the new version breaks | Fix it. If you are sure that it does not count: `control_plane.force_update = true` |
| An app gets `AccessDenied` | Wrong namespace or service account, or the pod is older than the entry | Compare with `apps`, and restart the pod |
| A node group update stops with `PodEvictionFailure` | A pod disruption budget lets no pod go | Fix the budget, or `force_update = true` |

Quotas: 100 clusters for each Region, 30 node groups for each cluster, 450 nodes for each group. [All of them](https://docs.aws.amazon.com/eks/latest/userguide/service-quotas.html) can be raised.

### Sandbox test

`tests/sandbox` makes a VPC with a NAT gateway, a prefix list, a placement group, reserved room for one server, and one cluster with three node groups. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test). It proves:

| Part | Settings |
| --- | --- |
| Cluster | `control_plane.own_egress`, `api.from_prefix_lists`, and an entry in `access` |
| Node group `main` | `cpu_credits`, `placement.group_name`, `update_count`, `update_strategy`, and `repair_settings` with a rule |
| Node group `reserved` | `capacity_reservation.id`, and the other two limits of `repair_settings` |
| Node group `virtual` | `cpu` with one thread and nested virtualization |
| Add-on `metrics_server` | `namespace`. `preserve` counts only at the end, when Terraform takes the add-on away |
| App `reader` | `session_tags = false` |

The run `cluster_again` must plan no change.

- It works only in `us-east-1`, because the zones are in the file. The version in `kubernetes_version` must still be in standard support.
- You pay for the cluster, four nodes, their disks and the NAT gateway while the test runs. The reserved room costs as much as a server from the start, also before its node runs.
- The service-linked roles of EKS and Auto Scaling stay. If the run breaks off, cancel the capacity reservation first: it costs money without a server too.

Not in the test:

| Setting | Reason |
| --- | --- |
| `control_plane.pod_scaling_interval` | Needs a tier above `standard`, which is expensive |
| `control_plane.force_update` | Counts only in an upgrade that AWS refuses because of its checks. The test cannot make such a problem |
| `node_groups[*].disk.snapshot_id` | Needs a snapshot of a Bottlerocket disk that is already filled with images |
| `node_groups[*].placement.tenancy` | Hardware of your own costs much more |
| `node_groups[*].capacity_reservation.resource_group_arn` | Needs a resource group with reservations. The test uses `id` |
| IPv6 ranges in `api` | Need a second cluster with `ip_family = "ipv6"` |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf). Start with `instance_types = ["t4g.medium"]`, as the group `main` does. It is ARM: build images for ARM64, or give an Intel type first, such as `t3.medium`.

A cluster with two node groups, one of them cheap and for batch work, rights for two teams and a pipeline, a bucket and a file system for pods, one app that reads a secret, Fargate for reports, backup, logs, alarms and messages.

`test_cluster` is a small second one with the settings that exclude those of the first or are rare: keys of AWS, no deletion protection, an own service range, a second login, a boundary for the roles, more policies for the nodes, longer support and Argo CD.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `kubernetes_version` | Such as `1.36`. | `string` | `**Required**` | Yes |
| `extended_support` | Stay on an old version for a much higher price. | `bool` | `false` | No |
| `subnet_ids` | Private subnets in two zones or more. | `list(string)` | `**Required**` | Yes |
| `security_group_ids` | Up to 4 more groups for the control plane. | `list(string)` | `[]` | No |
| `ip_family` | `ipv4` or `ipv6`. Cannot change. | `string` | `"ipv4"` | No |
| `service_cidr` | Range of the Kubernetes services. Cannot change. | `string` | `null` | No |
| `api` | `{ from_cidrs = {}, from_prefix_lists = {}, from_security_groups = {}, public = false, public_cidrs = [] }`. | `object({...})` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. Cannot change. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Cannot change. | `string` | `null` | With `customer_key` |
| `deletion_protection` | AWS refuses to delete the cluster. | `bool` | `true` | No |
| `zonal_shift` | Lets `network/arc` move traffic out of a zone. | `bool` | `false` | No |
| `control_plane` | `{ tier = "standard", event_ttl, node_ports = { from, to }, finished_pods, pack_nodes = false, pod_scaling_interval, force_update = false, own_egress = false }`. | `object({...})` | `{}` | No |
| `logs` | `{ create = false, types, retention_in_days = 3 }`. | `object({...})` | `{}` | No |
| `access` | Label to `{ principal_arn, permissions = {}, kubernetes_groups = [], user_name }`. | `map(object({...}))` | `**Required**` | Yes |
| `oidc_provider` | `{ name, issuer_url, client_id, username_claim, username_prefix, groups_claim, groups_prefix, required_claims }`. | `object({...})` | `null` | No |
| `node_groups` | Name to `{ instance_types, subnet_ids, spot = false, min_size = 1, max_size = 4, desired_size, ami_type, image_id, newest_image = false, release_version, user_data, labels, taints, security_group_ids, key_name, detailed_monitoring = false, disk = { size, type = "gp3", iops, throughput, encryption, kms_key_arn, device_name, snapshot_id }, metadata = { imdsv2_only = true, hop_limit = 1 }, update_percent = 33, update_count, update_strategy, force_update = false, repair = true, repair_settings = { parallel_count, parallel_percent, stop_above_count, stop_above_percent, rules = [{ condition, reason, wait_minutes, action }] }, capacity_reservation = { id, resource_group_arn }, placement = { group_name, tenancy = "default" }, cpu = { cores, threads_per_core, nested_virtualization = false }, cpu_credits, warm_pool = { state = "STOPPED", min_size = 0, max_prepared, reuse = false } }`. | `map(object({...}))` | `**Required**` | Yes |
| `node_role` | `{ arn, managed_policy_arns = [] }`. | `object({...})` | `null` | No |
| `session_manager` | Login to the nodes with Session Manager. | `bool` | `true` | No |
| `addons` | Name to `{ enabled = true, version, configuration, namespace, preserve = false, buckets, file_system_arns, certificate_authority_arns, kms_key_arns, service_accounts, managed_policy_arns, inline_policies }`. | `map(object({...}))` | `{}` | No |
| `apps` | Label to `{ namespace, service_account, managed_policy_arns, inline_policies, secret_arns, parameter_arns, kms_key_arns, role = { arn }, target_role_arn, session_tags = true }`. | `map(object({...}))` | `{}` | No |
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
