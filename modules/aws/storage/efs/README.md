# Amazon EFS Module

A shared file system for servers, containers and functions. Many can read and write the same files at the same time, over several zones.

With only the required inputs you get an encrypted file system in three zones that grows by itself, takes only encrypted connections, moves unused files to cheaper storage and has a backup every day.

### Architecture & Managed Resources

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
| `aws_efs_mount_target.this["<zone>"]` | One per subnet | `subnets`, `security_group_ids`, `ip_type` |
| `aws_efs_access_point.this["<label>"]` | One per entry | `access_points` |
| `aws_efs_backup_policy.this` | On | `automatic_backup` |
| `aws_efs_replication_configuration.this` | Off | `replica` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |

#### Who may use the files

| You want | Do |
| --- | --- |
| Everybody in the VPC that the security group lets in | Nothing: this is the default. They must use TLS (`mount -t efs -o tls`) |
| Only some IAM roles | `clients`. They mount with `-o tls,iam` |
| A role that sees only one folder | `clients[*].access_point` |
| A role of another account | Its ARN in `role_arns`, and a network connection to the VPC |

**A new file system belongs to root, and root of a client counts as nobody.** So a plain mount cannot write at first. Use an access point, whose folder gets your user, or set `allow_root = true` (or `root = true` for a client).

A role also needs `elasticfilesystem:ClientMount` and `ClientWrite` in its own policy when it is in another account.

#### Speed

| `throughput.mode` | Good for | Price |
| --- | --- | --- |
| `elastic` (default) | Nearly everything | For each GB read and written |
| `provisioned` | The same high load all day | Fixed, by `mib_per_second` |
| `bursting` | Old file systems. The speed depends on the size | In the storage |

#### Copy in another Region

AWS makes the copy and its file system, read-only and **without an entrance**. To use it after a disaster: remove `replica` here, then make entrances for it in the other Region. **Removing `replica` keeps the copy, and you go on paying for it.**

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `clients`, and `network/vpc-peering` or `network/transit-gateway/hub` |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | `replica` |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Two copies of one file system | Not supported by the provider | Use `copy_to` of `storage/backup` |

The old performance mode `maxIO` is left out: it is slower for each operation, and does not work with `elastic`.

### Security & Compliance Guardrails

- Connections without TLS are refused by the policy.
- No `clients` means that the network decides. Keep the security group narrow.
- An access point forces its user on everybody, so an app cannot pretend to be another one.

#### Key policy

A key of `security/kms` needs nothing more for this account. AWS uses it through the rights of who creates and mounts.

#### Baseline features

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
| Cost | By GB stored, read and written: [prices](https://aws.amazon.com/efs/pricing/). |

#### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `io_limit` | 95 percent for 15 minutes | Spread the load over more file systems |
| `stored_bytes` | 1 TB | Look for logs and old files, or raise the threshold |
| `burst_credits`, with `bursting` | Below 1 TB of credits | Change to `elastic` |
| `replica_late`, with `replica` | 1 hour behind | Look at the replication in EFS |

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

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "files"
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  security_group_ids = ["sg-0123456789abcdef0"]

  subnets = {
    eu-west-1a = "subnet-0123456789abcdef0"
    eu-west-1b = "subnet-0123456789abcdef1"
  }

  access_points = { app = {} }
}
```

### Complete Production Example

A network, two apps with their folders and rights, a copy in another Region and alarms.

These cannot be combined: `one_zone` and more than one subnet; `allow_root` and `clients`; `file_system_id` and `kms_key_arn` or `one_zone` in `replica`. `archive_after_days` counts only with `elastic` and without `one_zone`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "spare"
  region = "eu-central-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "kms_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "files-spare"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  vpc_id      = module.vpc.id

  ingress = {
    nfs = { cidr_ipv4 = "10.0.10.0/23", from_port = 2049, to_port = 2049, description = "NFS from the private subnets" }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "app"
  trusted_services = ["ecs-tasks.amazonaws.com"]
}

module "report_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "reports"
  trusted_services = ["lambda.amazonaws.com"]
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "files"
  kms_key_arn        = module.kms.arn
  subnets            = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids = [module.security_group.id]
  move_unused_files  = { after_days = 30, archive_after_days = 90, back_on_access = true }
  automatic_backup   = true

  access_points = {
    app     = { path = "/app", uid = 1000, gid = 1000, permissions = "0750" }
    reports = { path = "/app/reports", uid = 1001, gid = 1000 }
  }

  clients = {
    app     = { role_arns = [module.app_role.arn], access_point = "app" }
    reports = { role_arns = [module.report_role.arn], access_point = "reports", write = false }
  }

  replica = { region = "eu-central-1", kms_key_arn = module.kms_spare.arn }

  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { stored_bytes = 500000000000 } }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. **A change makes a new, empty file system.** | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. | `string` | `null` | With `customer_key` |
| `subnets` | Zone name to subnet ID. | `map(string)` | `**Required**` | Yes |
| `security_group_ids` | 1 to 5 groups that allow port 2049. | `list(string)` | `**Required**` | Yes |
| `ip_type` | `ipv4`, `ipv6` or `dualstack`. | `string` | `"ipv4"` | No |
| `one_zone` | Keep the files in one zone only. | `string` | `null` | No |
| `throughput` | `{ mode = "elastic", mib_per_second }`. | `object({...})` | `{}` | No |
| `move_unused_files` | `{ after_days = 30, archive_after_days = 90, back_on_access = false }`. `archive_after_days = 0` means never, and null switches all off. | `object({...})` | `{}` | No |
| `automatic_backup` | A backup every day for 35 days. | `bool` | `true` | No |
| `clients` | Label to `{ role_arns, write = true, root = false, access_point }`. | `map(object({...}))` | `{}` | No |
| `allow_root` | Root of a client may change every file. | `bool` | `false` | No |
| `access_points` | Label to `{ path, uid = 1000, gid = 1000, secondary_gids = [], permissions = "0755" }`. | `map(object({...}))` | `{}` | No |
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
