# Amazon EC2 Module

Servers: either **one server** that keeps its address and its data disks, or a **group** that grows, shrinks and replaces its servers by itself.

With only the required inputs and `single` you get one private server with the newest Amazon Linux 2023, an encrypted disk, login through Session Manager and protection against termination.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each kind of server. Take `compute/ecs` first: it needs no patches and no login |
| Price while idle | Each running server and its disks |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `single.subnet_id` | `network/vpc` `subnet_ids` | A private subnet, for one server |
| `group.subnet_ids` | `network/vpc` `subnet_ids` | A private tier in two zones or more, for a group |
| `security_group_ids` | `network/security-group` `id` | Who may connect, and where to |
| `target_group_arns` | `network/load-balancer` `target_group_arns` | Requests of users |
| `scaling.requests.load_balancer_arn` | `network/load-balancer` `arn` | Servers by the number of requests |
| `inline_policies` | `storage/s3/standard` `writer_policy_json`, `security/secrets-manager` `reader_policy_json`, `database/dynamodb` `writer_policy_json`, `security/ssm/patching` `node_policy_json` | What the code may use. Any output that ends with `_policy_json` fits |
| `backup.plan_id` | `storage/backup` `plan_ids` | Backups that nobody can delete |
| `backup.role_arn` | `storage/backup` `role_arn` | The role for these backups |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the disks |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a server that stops or fails |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `compute/ecs` `own_servers[*].auto_scaling_group_arn` |
| `id` | `network/global-accelerator` `listeners[*].endpoint_groups[*].endpoints[*].id`, `network/load-balancer` `target_groups[*].targets[*].id`, `network/vpc-lattice` `services[*].target_groups[*].targets[*].id` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `detailed_monitoring` | `false` | `false` | `true` | `true` |
| `alarms.create` | `false` | `true` | `true` | `true` |

With `group`: `min_size` and `max_size` of 1 and 2 in dev, 2 and 3 in uat, 2 and 4 in preprod, 3 or more in prod, and `spot` only in dev and uat. With `single`: a `schedule` stops the server at night in dev, and `termination_protection = false` there. No SSH keys and no public address in any environment.

## Architecture & Managed Resources

```mermaid
flowchart LR
  key[security/kms] -->|kms_key_arn| disks[Encrypted disks]
  sg[network/security-group] -->|security_group_ids| card
  subgraph single
    card["aws_network_interface.this"] --> server["aws_instance.this"]
    ip["aws_eip.this"] --> card
    server --- data["aws_ebs_volume.this[label]"]
    time["aws_scheduler_schedule.this"] -->|start, stop| server
  end
  subgraph group
    template["aws_launch_template.this"] --> asg["aws_autoscaling_group.this"]
    policies["aws_autoscaling_policy"] --> asg
    hooks["aws_autoscaling_lifecycle_hook.this[label]"] --> asg
  end
  role[module.role] --> server
  role --> template
  disks --> server
  disks --> template
  lb[network/load-balancer] -->|target_group_arns| server
  lb -->|target_group_arns| asg
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_instance.this`, `aws_network_interface.this` | With `single` | `single` and the common inputs |
| `aws_ebs_volume.this["<label>"]`, `aws_volume_attachment.this["<label>"]`, `terraform_data.disks` | With `single`, one per entry | `data_disks` |
| `aws_eip.this`, `aws_eip_association.this` | Off | `single.elastic_ip` |
| `aws_network_interface.extra["<label>"]`, `aws_network_interface_attachment.extra["<label>"]` | Off | `single.network_cards` |
| `aws_lb_target_group_attachment.this["<label>"]` | With `single`, one per entry | `target_group_arns` |
| `aws_scheduler_schedule.this["start"]`, `["stop"]`, `module.schedule_role` | Off | `single.schedule` |
| `aws_backup_selection.this` | Off | `backup` |
| `terraform_data.image` | With `single` | Replaces the server when `image` changes |
| `aws_launch_template.this`, `aws_autoscaling_group.this` | With `group` | `group` and the common inputs |
| `aws_autoscaling_policy.cpu` | With `group` | `scaling.cpu` |
| `aws_autoscaling_policy.requests`, `.queue`, `.forecast`, `aws_autoscaling_schedule.this["<label>"]` | Off | `scaling` |
| `aws_autoscaling_lifecycle_hook.this["<label>"]` | Off | `lifecycle_hooks` |
| `module.role` ([`security/iam/role`](../../security/iam/role/README.md)) | Unless `role` is set | `session_manager`, `managed_policy_arns`, `inline_policies` |
| `aws_iam_instance_profile.this`, `terraform_data.region` | Always | - |
| `aws_placement_group.this`, `aws_ec2_capacity_reservation.this["<subnet>"]` | Off | `placement.strategy`, `capacity_reservation.create` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |
| `aws_cloudwatch_event_rule.alert["<label>"]`, `aws_cloudwatch_event_target.alert["<label>"]` | Off | `alerts` |

### One server or a group

| | `single` | `group` |
| --- | --- | --- |
| Good for | A tool, a license server, an app that keeps files on its disk | A web app or a worker that can run more than once |
| Made from | The server directly | A launch template |
| `instance_type` changes | The same server, after a short stop | New servers, step by step |
| `image` changes | A new server, with downtime | New servers, step by step |
| Newest Amazon Linux | Only when the server is made | At the next apply after AWS has a new image |
| Private address | Stays, also with a new server | Changes with each server |
| Fixed public address | `elastic_ip` | No: use a load balancer |
| Data disks | Stay when the server is replaced | Deleted with each server |
| A server breaks | AWS moves it to other hardware | The group makes a new one |
| Backup | `backup` | No: keep the data in a database, EFS or S3 |

These need `group`: `scaling`, `spot`, `rolling_update`, `lifecycle_hooks`, `warm_pool`. `backup` needs `single`.

### Image

| `image` | You get |
| --- | --- |
| `{}` (default) | The newest Amazon Linux 2023, for ARM or Intel as `instance_type` needs |
| `{ id = "ami-..." }` | This image |
| `{ ssm_parameter_name = "/aws/service/..." }` | The image in this parameter, such as Ubuntu, Windows or the image for ECS |
| `{ id = "ami-...", owner_id = "444455556666" }` | An image that this account shares with you |

Only images of your account, of Amazon, of the AWS Marketplace and of `owner_id` are taken, so nobody can slip in an image with a similar name.

### Login

People log in with Session Manager: no key and no open port. The module only gives the servers the right to use it.

- **Who may log in, where and as which user:** [`account-settings/ssm`](../../account-settings/ssm/README.md).
- The server needs a way to SSM: a NAT gateway, or the endpoints `ssm`, `ssmmessages` and `ec2messages` of `network/vpc-endpoint`.
- `key_name` takes the name of a key pair that you have already. The module never makes a key, because its private part would be in the Terraform state.

### Disks

| Type | Size in GiB | `iops` | `throughput` in MiB/s |
| --- | --- | --- | --- |
| `gp3` (default) | 1 to 65536 | 3000 to 80000, 3000 when left out. Above 3000 at most 500 for each GiB | 125 to 2000, 125 when left out. At most a quarter of `iops` |
| `io2` | 4 to 65536 | 100 to 256000, required. At most 1,000 for each GiB | - |
| `st1`, `sc1`, only `data_disks` | 125 to 16384 | - | - |

AWS shows the disk under another name on newer types, such as `/dev/nvme1n1`. A new disk is empty: make a file system on it and mount it in `user_data`.

### Scaling

| You want | Input |
| --- | --- |
| Hold the CPU at a level | `scaling.cpu`, 60 percent by default |
| One server for so many requests | `scaling.requests`, with an application load balancer |
| One server for so many waiting messages | `scaling.queue` |
| More servers before the daily rush | `scaling.forecast`: first `watch`, and `on` when the forecast is good |
| Other limits by time | `scaling.schedules` |

With several of them the group takes the highest number. **`desired_size` puts the number back at each apply**, so leave it out when something scales. A `min_size` or `max_size` changed by a schedule shows up in the next plan and goes back to your input.

### Updates of a group

Each change of the template starts a rolling update: a new server first, then an old one goes. It goes back to the last template when it fails. Terraform does not wait for the end, so use `alerts` to hear about it.

**With `scale_in_protection = true` the update leaves the protected servers out**, and they keep the old image without a message. `protected_servers = "Refresh"` replaces them too, `"Wait"` waits until you take the protection away.

### Lifecycle hooks

A hook stops a server for a while before it gets traffic (`launch`) or before it is deleted (`terminate`). EventBridge gets an event, and your function does its work and then calls `CompleteLifecycleAction`.

- **Without that call the server waits for all of `wait_seconds`**, and then `if_no_answer` counts. A `launch` hook with `ABANDON` that nobody answers deletes every new server, again and again.
- The hooks are in the group from its first server on. A later change of a hook does not touch the running servers: the group ignores its first list
  (`initial_lifecycle_hook`), and each hook is changed by itself.

### Servers for ECS

Pass `arn` to a capacity provider of ECS. Set `scaling = { cpu = 0 }`, because only ECS may scale the group. Set `scale_in_protection = true` and `rolling_update = { protected_servers = "Refresh" }` when ECS protects busy servers, `metadata.hop_limit = 2` when containers read the metadata, and an ECS image in `image.ssm_parameter_name`. **Set `tags = { AmazonECSManaged = "true" }` too:** ECS adds this tag to the group, without it here Terraform takes it away, and ECS cannot scale the group any more.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Not needed: a server is reached over the network. Connect the VPCs with `network/vpc-peering` or `network/transit-gateway/hub` |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key and subnets of that Region |
| Copy it to other Regions | Not supported by AWS for servers. Copy the backups with `copy_to` of `storage/backup` |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Metrics for memory and free disk space | CloudWatch agent on the server, for example with `security/ssm/node-management` | Give the role `CloudWatchAgentServerPolicy` with `managed_policy_arns` |
| Protection of a disk against deletion | Not offered by AWS | Leave `final_snapshots` on |

Not covered: launch configurations and Spot Fleet, because AWS has newer ways; Dedicated Hosts and Mac servers; hibernation; IPv6 addresses of your choice; a launch template of your own, because the module could not promise encryption and IMDSv2 then.

## Security & Compliance Guardrails

- Only IMDSv2 is allowed, so a hole in your app cannot simply read the rights of the server.
- No public address, no key and no open port by default.
- **`user_data` is not secret.** Read secrets on the server with its role.
- The role of the schedule may start and stop only this server.

### Key policy

A key of `security/kms` works for `single` without more. **For a `group` the key must name the Auto Scaling role of AWS**, or no server starts:

```hcl
key_user_arns   = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
grant_user_arns = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
```

AWS makes this role with the first Auto Scaling group of an account. In a new account make it before the key: `aws iam create-service-linked-role --aws-service-name autoscaling.amazonaws.com`. See [the guide](https://docs.aws.amazon.com/autoscaling/ec2/userguide/key-policy-requirements-EBS-encryption.html).

With `encryption = "aws_key"` EBS uses the default key of the account, which `account-settings/ec2` can set. Encryption cannot be switched off here.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | On for `single` (`termination_protection`). AWS has none for a group. `scale_in_protection` is off. |
| Backup | Off. `backup` adds a single server to a plan. Data disks keep a last snapshot when Terraform deletes them. |
| Encryption | All disks, with your key by default. `encryption = "aws_key"` uses the key of the account. |
| Encryption in transit | Up to your app and the load balancer. Between newer types AWS encrypts by itself. |
| Logging | EC2 has no log of its own. Send logs with the CloudWatch agent. |
| Alarms | Off. See [Alarms](#alarms) and [Alerts](#alerts). |
| IAM | A role with only Session Manager. Add rights with `managed_policy_arns` and `inline_policies`. |
| Public access | None. `single.elastic_ip` or `group.public_ips` gives public addresses. |
| High availability | A group runs in two zones or more. A single server is in one zone. |
| Secrets | None, and none is created. |
| Cost | For each running second and each disk: [prices](https://aws.amazon.com/ec2/pricing/). See [Cost](#cost). |

### Cost

| Costs extra | When |
| --- | --- |
| `elastic_ip`, `public_ips` | Every hour for each address, also when the server is stopped |
| `capacity_reservation.create` | The full price of the server, **also when it is not used** |
| `placement.tenancy = "dedicated"` | A fee for each hour and Region, and higher prices |
| `cpu_credits = "unlimited"` | When a `t` type uses more than its share. This is the default of AWS for `t3`, `t3a` and `t4g` |
| `detailed_monitoring` | Each server |
| `warm_pool` | The disks of the stopped servers, or the servers with `Running` |

A stopped server costs nothing, but its disks do.

### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `cpu` | 90 percent for 15 minutes | Look at what uses it, or take more or larger servers |
| `status_check` | A failed check for 3 minutes | Look at the system log, and restart the server |
| `disk_check` | A disk that cannot be reached for 3 minutes | Look at the disks and the AWS Health Dashboard |
| `surplus_credits`, for `t` types that are not `standard` | Extra CPU that you pay for | Take a larger type |
| `servers_low`, for a group | Fewer than `min_size` for 5 minutes | Look at the activity of the group |
| `max_size_reached`, for a group | `max_size` for 15 minutes | Raise `max_size`, or find the reason |

A server that its schedule stops sends no data, and that is no alarm.

### Alerts

| Kind | Events | Without `events` |
| --- | --- | --- |
| `single` | `running`, `stopped`, `terminated` | `stopped`, `terminated` |
| `group` | `launched`, `launch_failed`, `terminated`, `terminate_failed`, `update_started`, `update_succeeded`, `update_failed`, `update_rolled_back` | All that failed, and `update_rolled_back` |

The topic must allow `events.amazonaws.com`, see the complete example.

### Lifecycle and Recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name` | New servers |
| Taking away `capacity_reservation`, `cpu_credits` of a single server, or the last entry of `target_group_arns` of a group | **Nothing changes in AWS.** Change it there by hand first |
| Taking away an entry of `data_disks` with `single`, or changing its `device_name` | **The server is stopped and stays stopped**, and no plan shows it. Start it by hand: `aws ec2 start-instances --instance-ids <id>` |
| `single` to `group` or back | New servers. Data disks of the single server are deleted, after a last snapshot |
| `image`, `key_name`, `encryption`, `kms_key_arn` with `single` | **A new server. Everything on its system disk is gone.** Its address and data disks stay |
| `user_data` with `single` | A restart. The script does not run again, unless `replace_on_user_data = true` |
| `instance_type`, `placement` with `single` | A restart, or a new server when AWS cannot change it |
| `placement.strategy`, `placement.partitions` | **The apply fails while servers are in the placement group.** End them first, or make new servers with another `name` |
| `placement.strategy = "cluster"` for a `capacity_reservation.create` that exists | The reservation stays outside of the placement group, and each plan shows it. Make it again with `terraform apply -replace=<address>` |
| `single.subnet_id` | A new server with a new address. With data disks only in the same zone |
| Anything of the template with `group` | A rolling update |

- **Turn off the protection first.** Before a change that replaces or destroys a single server, apply `termination_protection = false` alone. Otherwise the apply stops half way: the data disks are off, but the old server is still there. Then set it to `false` and apply again.
- **The key and the zone of data disks cannot change.** The plan stops, because AWS would make empty disks. To move them: make a snapshot of each disk, remove `data_disks` and apply, which stops the server, add them again with `snapshot_id` and the new key or subnet, and start the server by hand.
- **Do not set `depends_on` on the module.** Terraform would read the image and the zone only during the apply, and could plan changes that are not needed.
- Coming from an older version of this module: the inputs are new, and AWS makes the servers again. This way has not been tested.

### If something fails

| You see | Reason | Do |
| --- | --- | --- |
| A group starts servers that end at once, with `Client.InternalError` | The key does not allow the Auto Scaling role | [Key policy](#key-policy) |
| Servers of a group are replaced again and again | The health check of the target group fails, or a hook ends with `ABANDON` | Look at the activity of the group, raise `health_check_grace` |
| The apply waits 10 minutes and fails | The servers do not get healthy | The same. `wait_for_capacity = "0"` does not wait |
| A server is not in Session Manager | No way to SSM, or an own `role` without the policy | [Login](#login) |
| `InsufficientInstanceCapacity` | The zone has no room for this type | More zones, or `other_instance_types` |
| `VcpuLimitExceeded` | The quota of the account | Raise it in Service Quotas |

Quotas: vCPUs for each family, 5 Elastic IPs for each Region, 5 security groups for each network card. [All of them](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-resource-limits.html) can be raised.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A web app in a group behind a load balancer, and a single server for reports with a fixed address, a data disk, a backup and office hours.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `single` | `{ subnet_id, private_ip, elastic_ip = { existing = { allocation_id } }, network_cards, source_dest_check = true, termination_protection = true, recovery = true, final_snapshots = true, replace_on_user_data = false, schedule = { start, stop, timezone = "UTC" } }`. Each network card: `{ index, subnet_id, security_group_ids, private_ip }`. | `object({...})` | `null` | This or `group` |
| `group` | `{ subnet_ids, one_zone = false, min_size = 2, max_size = 4, desired_size, other_instance_types = [], public_ips = false, health_check_grace = 300, warmup_seconds = 120, max_age_days = 0, scale_in_protection = false, termination_policies = [], wait_for_capacity = "10m" }`. | `object({...})` | `null` | This or `single` |
| `instance_type` | Size of the server, such as `t4g.small`. | `string` | `**Required**` | Yes |
| `image` | `{ id, ssm_parameter_name, owner_id }`. | `object({...})` | `{}` | No |
| `user_data` | Script for the first start, at most 16 KB. No secrets. | `string` | `null` | No |
| `key_name` | Name of an existing key pair. Null or empty for none. | `string` | `null` | No |
| `security_group_ids` | 1 to 16 security groups. | `list(string)` | `**Required**` | Yes |
| `target_group_arns` | Label to target group with `target_type` `instance`. | `map(string)` | `{}` | No |
| `role` | `{ arn }` of your own role. | `object({...})` | `null` | No |
| `session_manager` | Lets people log in with Session Manager. | `bool` | `true` | No |
| `managed_policy_arns` | More policies for the role. | `list(string)` | `[]` | No |
| `inline_policies` | Name to JSON of own policies. | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | Boundary of the roles. | `string` | `null` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. | `string` | `null` | With `customer_key` |
| `root_disk` | `{ size, type = "gp3", iops, throughput }`. | `object({...})` | `{}` | No |
| `data_disks` | Label to `{ device_name, size, type = "gp3", iops, throughput, snapshot_id }`. | `map(object({...}))` | `{}` | No |
| `metadata` | `{ hop_limit = 1, tags = false }`. | `object({...})` | `{}` | No |
| `cpu_credits` | `standard` or `unlimited`, for `t` types. | `string` | `null` | No |
| `detailed_monitoring` | Metrics each minute. | `bool` | `false` | No |
| `placement` | `{ strategy, partitions, group_name, tenancy = "default" }`. | `object({...})` | `{}` | No |
| `capacity_reservation` | `{ create = false, servers_per_subnet = 1, ids = [], resource_group_arn, only = false }`. | `object({...})` | `null` | No |
| `scaling` | `{ cpu = 60, requests = { per_server, load_balancer_arn, target_group }, queue = { name, messages_per_server }, forecast = "off", schedules }`. Each schedule: `{ cron, timezone = "UTC", min_size, max_size, desired_size }`. | `object({...})` | `{}` | No |
| `spot` | `{ percent, on_demand_base = 0, max_price }`. | `object({...})` | `null` | No |
| `rolling_update` | `{ enabled = true, min_healthy = 100, max_healthy = 110, auto_rollback = true, alarm_names = [], checkpoints = { percentages, wait_seconds = 3600 }, protected_servers = "Ignore" }`. | `object({...})` | `{}` | No |
| `lifecycle_hooks` | Label to `{ on, wait_seconds, if_no_answer, metadata, notify = { target_arn, role_arn } }`. | `map(object({...}))` | `{}` | No |
| `warm_pool` | `{ state = "Stopped", min_size = 0, max_prepared, reuse = false }`. | `object({...})` | `null` | No |
| `backup` | `{ plan_id, role_arn }`. | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the server, or name of the group. | No |
| `arn` | ARN of the server or of the group, for `network/arc` and ECS. | No |
| `private_ip` | Private address of a single server, for `network/route53/zone`. | No |
| `public_ip` | Fixed public address that the module made. Null without one. | No |
| `role_arn` | ARN of the role, for policies of buckets, queues, keys and secrets. | No |
| `launch_template_id` | ID of the template. Null for a single server. | No |
| `data_disk_ids` | Label to ID of the data disks of a single server. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |
