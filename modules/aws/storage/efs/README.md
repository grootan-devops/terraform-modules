# Amazon EFS Module

A shared file system for servers, containers and functions. Many can read and write the same files at the same time, over several zones.

With only the required inputs you get an encrypted file system in three zones that grows by itself, takes only encrypted connections, moves unused files to cheaper storage and has a backup every day.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for the files that several servers, containers or functions of an app share. For one user of the files take a bucket |
| Price while idle | Storage, and the daily backup. `throughput` in the mode `provisioned` has a fixed price |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `subnets` | `network/vpc` `subnet_ids_by_zone` | A private tier, one subnet for each zone |
| `security_group_ids` | `network/security-group` `id` | Only the groups of the apps may connect, on port 2049 |
| `clients[*].role_arns` | `security/iam/role` `arn`, `compute/lambda` `role_arn` | Who may read and write |
| `replica.kms_key_arn` | `security/kms` `arn` | A key in the other Region |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the files |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `access_point_arns` | `compute/batch` `job_definitions[*].volumes[*].efs.access_point_arn`, `compute/ecs` `services[*].volumes[*].efs.access_point_arn`, `compute/lambda` `file_system.arn` |
| `arn` | `compute/batch` `job_definitions[*].volumes[*].efs.file_system_arn`, `compute/ecs` `services[*].volumes[*].efs.file_system_arn`, `compute/eks` `addons[*].file_system_arns`, `storage/backup` `plans[*].resources.arns` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `automatic_backup` | `false` | `true` | `true` | `true` |
| `alarms.create` | `false` | `true` | `true` | `true` |

In dev `one_zone` with the name of a zone makes it cheaper. All others keep the files in several zones. `replica` only in prod. It cannot be protected against deletion: let only the pipeline destroy.

## Architecture & Managed Resources

```mermaid
flowchart LR
  subnets[network/vpc] -->|subnets| target["aws_efs_mount_target.this[zone]"]
  group[network/security-group] --> target
  target --> fs["aws_efs_file_system.this"]
  key[security/kms] -->|kms_key_arn| fs
  points[access_points] --> point["aws_efs_access_point.this[label]"] --> fs
  clients[clients] --> policy["aws_efs_file_system_policy.this"] --> fs
  fs --> backup["aws_efs_backup_policy.this"]
  fs --> replica["aws_efs_replication_configuration.this"] --> other[Another Region]
  fs --> alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_efs_file_system.this` | Always | The inputs below |
| `aws_efs_file_system_policy.this` | Always | `clients`, `allow_root` |
| `aws_efs_mount_target.this["<zone>"]` | One per subnet | `subnets`, `security_group_ids`, `ip_type`, `fixed_ips` |
| `aws_efs_access_point.this["<label>"]` | One per entry | `access_points` |
| `aws_efs_backup_policy.this` | On | `automatic_backup` |
| `aws_efs_replication_configuration.this` | Off | `replica` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |

### Who may use the files

| You want | Do |
| --- | --- |
| Everybody in the VPC that the security group lets in | Nothing: this is the default. They must use TLS (`mount -t efs -o tls`) |
| Only some IAM roles | `clients`. They mount with `-o tls,iam` |
| A role that sees only one folder | `clients[*].access_point` |
| A role of another account | Its ARN in `role_arns`, and a network connection to the VPC |

**A new file system belongs to root, and root of a client counts as nobody.** So a plain mount cannot write at first. Use an access point, whose folder gets your user, or set `allow_root = true` (or `root = true` for a client).

A role also needs `elasticfilesystem:ClientMount` and `ClientWrite` in its own policy when it is in another account.

### Speed

| `throughput.mode` | Good for | Price |
| --- | --- | --- |
| `elastic` (default) | Nearly everything | For each GB read and written |
| `provisioned` | The same high load all day | Fixed, by `mib_per_second` |
| `bursting` | Old file systems. The speed depends on the size | In the storage |

### Copy in another Region

AWS makes the copy and its file system, read-only and **without an entrance**. To use it after a disaster: remove `replica` here, then make entrances for it in the other Region. **Removing `replica` keeps the copy, and you go on paying for it.**

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `clients`, and `network/vpc-peering` or `network/transit-gateway/hub` |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | `replica` |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Two copies of one file system | Not supported by the provider | Use `copy_to` of `storage/backup` |

### Not covered

| Left out | Reason |
| --- | --- |
| The performance mode `maxIO` | It is slower for each operation, and does not work with `elastic` |
| `creation_token` | It only stops a second file system by the same request. The provider makes one by itself |
| `bypass_policy_lockout_safety_check` | It would let a policy through that locks Terraform out of the policy |

## Security & Compliance Guardrails

- Connections without TLS are refused by the policy.
- No `clients` means that the network decides. Keep the security group narrow.
- An access point forces its user on everybody, so an app cannot pretend to be another one.

### Key policy

A key of `security/kms` needs nothing more for this account. AWS uses it through the rights of who creates and mounts.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | **Not offered by AWS: a destroy deletes all files.** The backups stay until their end. |
| Backup | Every day, kept for 35 days. For other rules use `storage/backup` with `automatic_backup = false`. |
| Encryption | Your key by default. `encryption = "aws_key"` uses the key of AWS. |
| Encryption in transit | Forced by the policy. |
| Logging | EFS has no access log. Changes of settings are in CloudTrail. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | The module makes no role. `clients` names yours. |
| Public access | None: entrances have only private addresses. |
| High availability | Three zones. `one_zone` gives that up for a lower price. |
| Secrets | None. |
| Cost | By GB stored, read and written, and by GB of the backups: [prices](https://aws.amazon.com/efs/pricing/). The backup is on by default and costs several times as much as unused files in the cheap storage. |

### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `io_limit` | 95 percent for 15 minutes | Spread the load over more file systems |
| `stored_bytes` | 1 TB | Look for logs and old files, or raise the threshold |
| `burst_credits`, with `bursting` | Below 1 TB of credits | Change to `elastic` |
| `replica_late`, with `replica` | 1 hour behind | Look at the replication in EFS |

### Sandbox test

`tests/sandbox` creates a VPC with IPv6, a security group, a key, and a file system with an entrance, an access point and alarms. Then it lets in only one role,
and at last gives the entrance own IPv4 and IPv6 addresses (`fixed_ips`). It checks that the files stay. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_zone=<zone of your Region>` and `-var sandbox_principal_arn=<ARN of an IAM role>`.
- It costs very little: the file system is empty.
- Not covered: `replica`, `one_zone`, provisioned `throughput`, and a client that mounts the files.
- The KMS key stays in "Pending deletion" for 7 days.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

- `files`: two apps with their folders and rights, a copy in another Region that AWS makes, fixed addresses and alarms.
- `cache`: files that may be lost, in one zone, with the key of AWS and a fixed speed.
- `archive` copies into `archive_spare`, a file system of your own in the other Region, which allows it with `allow_becoming_replica`.

These cannot be combined: `one_zone` and more than one subnet; `allow_root` and `clients`; `file_system_id` and `kms_key_arn` or `one_zone` in `replica`. `archive_after_days` counts only with `elastic` and without `one_zone`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. **A change makes a new, empty file system.** | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. | `string` | `null` | With `customer_key` |
| `subnets` | Zone name to subnet ID. | `map(string)` | `**Required**` | Yes |
| `security_group_ids` | 1 to 16 groups that allow port 2049. More than 5 need a higher quota of the VPC. | `list(string)` | `**Required**` | Yes |
| `ip_type` | `ipv4`, `ipv6` or `dualstack`. | `string` | `"ipv4"` | No |
| `fixed_ips` | Zone name to `{ ipv4, ipv6 }`: own addresses of the entrances. A change makes the entrance again. Without the entry it keeps its address. | `map(object({...}))` | `{}` | No |
| `one_zone` | Keep the files in one zone only. | `string` | `null` | No |
| `throughput` | `{ mode = "elastic", mib_per_second }`. | `object({...})` | `{}` | No |
| `move_unused_files` | `{ after_days = 30, archive_after_days = 90, back_on_access = false }`. `archive_after_days = 0` means never, and null switches all off. | `object({...})` | `{}` | No |
| `automatic_backup` | A backup every day for 35 days. | `bool` | `true` | No |
| `clients` | Label to `{ role_arns, write = true, root = false, access_point }`. | `map(object({...}))` | `{}` | No |
| `allow_root` | Root of a client may change every file. | `bool` | `false` | No |
| `access_points` | Label to `{ path = "/<label>", uid = 1000, gid = 1000, secondary_gids = [], permissions = "0755" }`. The path `/` is everything. | `map(object({...}))` | `{}` | No |
| `replica` | `{ region, kms_key_arn, one_zone, file_system_id }`. | `object({...})` | `null` | No |
| `allow_becoming_replica` | Another file system may overwrite this one. | `bool` | `false` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the file system. | No |
| `arn` | ARN of the file system. | No |
| `dns_name` | Name for the mount command. | No |
| `mount_target_ids` | Zone to the ID of its entrance. | No |
| `access_point_ids` | Label to ID. | No |
| `access_point_arns` | Label to ARN. | No |
| `replica_id` | ID of the copy. Null without one. | No |
| `alarm_arns` | Alarm key to ARN. | No |
