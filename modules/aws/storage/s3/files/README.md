# Amazon S3 Files Module

Use a bucket, or one folder of it, as a normal shared file system for servers, containers and functions. Apps open and save files; AWS keeps the bucket and the file system the same in both directions.

With only the required inputs you get an encrypted file system on your bucket with the role that AWS needs for it, an entrance in each of your subnets, and a policy that refuses connections from outside the VPC.

### Architecture & Managed Resources

```mermaid
flowchart LR
  bucket[storage/s3/standard] -->|bucket_arn| fs["aws_s3files_file_system.this"]
  key[security/kms] -->|kms_key_arn| fs
  role["module.sync_role"] -->|role_arn| fs
  subnets[network/vpc] -->|subnets| target["aws_s3files_mount_target.this[zone]"] --> fs
  group[network/security-group] -->|security_group_ids| target
  cache[cache] --> sync["aws_s3files_synchronization_configuration.this"] --> fs
  points[access_points] --> point["aws_s3files_access_point.this[label]"] --> fs
  clients[clients] --> policy["aws_s3files_file_system_policy.this"] --> fs
  point -->|access_point_arns| lambda[compute/lambda]
  fs -->|writer_policy_json| approle[security/iam/role]
  fs --> alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_s3files_file_system.this` | Always | `bucket_arn`, `prefix`, `encryption`, `accept_large_bucket` |
| `aws_s3files_synchronization_configuration.this` | Always | `cache` |
| `aws_s3files_mount_target.this["<zone>"]` | One per subnet | `subnets`, `security_group_ids`, `ip_type` |
| `aws_s3files_access_point.this["<label>"]` | One per entry | `access_points` |
| `aws_s3files_file_system_policy.this` | On | `allow_outside_vpc`, `clients`, `blocked_role_arns` |
| `module.sync_role` ([`security/iam/role`](../../../security/iam/role/README.md)) | On | `sync_role` |
| `terraform_data.region`, `terraform_data.ip_type` | Always | Keep the name of the role, and make new entrances for a new `ip_type` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Files that also exist as objects in S3 | This module |
| Files only for servers, with very many small changes or renames | [`storage/efs`](../../efs/README.md) |
| Only a part of the bucket | `prefix`. Take the smallest folder that the app needs |
| Files in a Lambda function | `access_points`, then `file_system = { arn = module.files.access_point_arns["app"], bucket_arn = ... }` of `compute/lambda` |
| Files on a server or in a container | `writer_policy_json` or `reader_policy_json` in the role |
| Clients without a VPC, such as AI agents | `allow_outside_vpc = true` |
| Fast reads of files that many read again and again | A higher `cache.max_bytes` |
| The lowest price | `cache = { max_bytes = 0 }`: every read comes from the bucket |

**The bucket needs versioning, and SSE-S3 or SSE-KMS.** `storage/s3/standard` has both by default. Pass `module.bucket.ready.arn`, not `arn`: it waits until versioning is on.

#### How the files stay the same

- **A changed file** goes to the bucket after 60 seconds without a new change, as a new version.
- **A changed object** comes to the file system by itself.
- **Both changed at the same time:** the bucket wins. The other file goes to `.s3files-lost+found-<id>` in the top folder, stays there and costs money. Let either the apps or the bucket write, not both.
- **Renaming a folder** copies and deletes each object in it. With millions of files this takes hours and costs many requests.
- **Old versions** cost storage. Set `lifecycle_rules` of `storage/s3/standard`.
- Objects in Glacier Flexible Retrieval, Deep Archive and the archive tiers of Intelligent-Tiering cannot be read here.

#### Who may use the files

AWS always asks for IAM rights and TLS; there is no access without a role.

| You want | Do |
| --- | --- |
| A role of this account | Give it `writer_policy_json` or `reader_policy_json` |
| A role that sees only one folder | `clients[*].access_points`. It is refused at every other entrance |
| A role of another account | `clients`, the same rights in its own policy, and a network connection |
| A role that must never get in | `blocked_role_arns` |

- **`clients` gives rights. It does not lock out the other roles of this account** that have `s3files:ClientMount` in their own policy.
- **A folder limits only the file system, not S3.** `reader_policy_json` and `writer_policy_json` also allow reading every object below `prefix` directly from the bucket, which makes big reads fast. For a role that may see only one folder, write an own policy with that folder.
- **A folder that is already in the bucket belongs to root**, so the user of an access point can read it but not write. `uid`, `gid` and `permissions` count only for a new folder. [How to change the owner](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-posix-permissions.html).

#### Mount it

```bash
sudo mount -t s3files -o accesspoint=<access point ID> <file system ID>:/ /mnt/files
```

It needs `amazon-efs-utils` 3.0.0, or 4.0.0 without a VPC.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }`. The bucket must be in the same account, because the role of the module works only there |
| Use it from another account | `clients`, and `network/vpc-peering` or `network/transit-gateway/hub`. Lambda works only in the same account |
| Create it in another Region | `providers = { aws = aws.<alias> }`. The bucket, the keys and the clients must be there too |
| Copy it to other Regions | Not supported by AWS. Copy the bucket with `replication` of `storage/s3/standard`, and make a second file system there |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Delete with changes that are not in the bucket yet (`forceDelete`) | `aws s3files delete-file-system --force-delete` ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/48725)) | Wait until the bucket has everything. The option loses those files |

#### Not covered

| Left out | Reason |
| --- | --- |
| Fixed addresses of the entrances (`ipv4_address`, `ipv6_address`) | The mount helper finds the entrance by itself |
| `latest_version_number` | AWS counts it, and Terraform is the only one that changes the rules |

#### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `bucket_arn`, `prefix`, `encryption`, `kms_key_arn`, `sync_role.role`, `application`, `environment`, `name` | A new file system with a new ID, new entrances and access points. Files in the bucket stay. Mount again |
| `ip_type`, a subnet | New entrances. The files cannot be reached for some minutes |
| `access_points` | A new access point with a new ARN. The files stay |
| `cache`, `clients`, `security_group_ids`, `tags`, `alarms` | Changed in place |

### Security & Compliance Guardrails

- Every connection uses TLS and IAM. AWS allows nothing else.
- Without `allow_outside_vpc` the policy refuses the S3 Files Endpoints for everybody, also for admins.
- The sync role trusts only S3 Files in this account and Region. It may use only the objects below `prefix`, and the keys only through S3 and for this bucket.
- AWS documents the rights of this role with `*` in the actions. The module names each action, without those for ACLs, legal holds and retention. Do not change the role by hand, and leave the EventBridge rule `DO-NOT-DELETE-S3-Files...` alone: without it the file system does not see new objects.
- `events:ListRules` and similar read actions work on `rule/*` of this account and Region, as AWS asks for it.

#### Key policy

A key of `security/kms` needs nothing more in the same account. AWS uses the key of the file system through a grant of whoever creates it, who needs `kms:CreateGrant`, `kms:DescribeKey`, `kms:Decrypt` and `kms:GenerateDataKeyWithoutPlaintext`. If the bucket uses a different key, put it in `bucket_kms_key_arns`. A key policy or bucket policy that names single roles must allow `sync_role_arn`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. It refuses a delete only while changes are not in the bucket yet. **A destroy keeps the bucket and its files.** |
| Backup | The files are in the bucket: its versions, and `storage/backup`. Files in lost and found are only here. |
| Encryption | Your key by default. `encryption = "aws_key"` uses the key of AWS. |
| Encryption in transit | Always, by AWS. |
| Logging | S3 Files has no access log. Changes of settings are in CloudTrail. The mount helper writes names of files to `/var/log/amazon/efs` on the server. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | The role of the module, with your boundary and policies in `sync_role`, or your own role. |
| Public access | None. `allow_outside_vpc` lets clients in AWS and in the same Region connect without a VPC, still only with IAM rights. |
| High availability | The data is in several zones. Give a subnet for each zone that you use. |
| Secrets | None. |
| Cost | By GB on the fast storage, and by GB read and written there, at least 32 KB each: [prices](https://aws.amazon.com/s3/pricing/). No fixed price. `cache` controls it. |

#### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `import_failures` | 1 file | Look at the rights of the sync role, the bucket policy and the key |
| `export_failures` | 1 file | The same, and the length of the path. AWS does not try again: save the file again |
| `import_late` | 1 hour behind for 15 minutes | Look for many changes in the bucket |
| `export_late` | 1 hour behind for 15 minutes | Look for a renamed big folder |
| `lost_files` | 1 file | Copy it back from lost and found, or delete it |
| `stored_bytes` | 1 TB on the fast storage | Lower `cache.max_bytes` or `cache.unused_days` |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: S3 Files is on none of the AWS lists of ending services, and no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/files?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "files"
  bucket_arn         = "arn:aws:s3:::shop-dev-files"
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

A bucket with its file system, a server and a function with their own folders, a role that is refused, own rules for two folders, and alarms.

These cannot be combined: `sync_role.role` and its other two fields; a role in `clients` and in `blocked_role_arns`; empty `subnets` without `allow_outside_vpc`.

```hcl
provider "aws" {
  region = "eu-west-1"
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

module "bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms.arn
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

  application             = "shop"
  environment             = "prod"
  name                    = "app"
  create_instance_profile = true

  inline_policies = {
    use-files = { json = module.files.writer_policy_json }
  }
}

module "report_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "reports"
  trusted_services = ["lambda.amazonaws.com"]
}

module "agent_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "agent"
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
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/files?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "files"
  tags                = { Team = "data" }
  bucket_arn          = module.bucket.ready.arn
  bucket_kms_key_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"]
  prefix              = "data/"
  accept_large_bucket = false
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  subnets             = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids  = [module.security_group.id]
  ip_type             = "ipv4"
  allow_outside_vpc   = true

  cache = {
    max_bytes   = 131072
    load_on     = "file"
    unused_days = 7
    folders = {
      "settings/" = { max_bytes = 1048576, load_on = "folder" }
      "archive/"  = { max_bytes = 0 }
    }
  }

  access_points = {
    app     = { path = "/app", uid = 1000, gid = 1000, permissions = "0750" }
    reports = { path = "/app/reports", uid = 1001, gid = 1000, secondary_gids = [1002] }
  }

  clients = {
    app     = { role_arns = [module.app_role.arn], access_points = ["app"] }
    reports = { role_arns = [module.report_role.arn], access_points = ["reports"], write = false }
  }

  blocked_role_arns = [module.agent_role.arn]

  sync_role = {
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["import_late"]
    thresholds    = { stored_bytes = 500000000000 }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new file system and a new role. The files stay in the bucket. | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new file system and a new role. The files stay in the bucket. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `bucket_arn` | ARN of the bucket to use as a file system, in the same Region and with versioning on. Pass ready.arn of storage/s3/standard, which waits for versioning. A change makes a new file system. | `string` | `**Required**` | Yes |
| `bucket_kms_key_arns` | Other KMS keys that encrypt files in the bucket. kms_key_arn is always allowed, so leave this empty when the bucket uses the same key. | `list(string)` | `[]` | No |
| `prefix` | Only this folder of the bucket, such as data/ with / at the end. Null (default) is the whole bucket. Use the smallest folder that the app needs. A change makes a new file system. | `string` | `null` | No |
| `accept_large_bucket` | Create the file system also when the bucket or prefix has about 12 million files or more. AWS refuses this by default, because renaming a folder then takes hours and costs many requests. | `bool` | `false` | No |
| `encryption` | Encryption of the fast storage of the file system: customer_key uses kms_key_arn, aws_key uses the key of AWS. The bucket has its own setting. A change makes a new file system. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key for the fast storage, in the same Region. Needed with encryption customer_key. Create it with security/kms. | `string` | `null` | With `customer_key` |
| `subnets` | Subnets that get an entrance (mount target), by zone name, such as { eu-west-1a = subnet-... }. One for each zone in which something uses the files, all in one VPC. subnet_ids_by_zone of network/vpc fits. Only with allow_outside_vpc may it be empty. | `map(string)` | `{}` | No |
| `security_group_ids` | Security groups of the entrances, 1 to 16. They must allow port 2049 from your servers, containers or functions. Needed with subnets. Make them with network/security-group. | `list(string)` | `[]` | No |
| `ip_type` | Addresses of the entrances: ipv4 (default), ipv6 or dualstack. It must fit the subnets. A change makes the entrances again, and the files cannot be reached for some minutes. | `string` | `"ipv4"` | No |
| `allow_outside_vpc` | Let clients without a VPC, such as AI agents, connect over the S3 Files Endpoints of AWS on port 443. They still need IAM rights and must run in AWS in the same Region. false (default) refuses this way for everybody. | `bool` | `false` | No |
| `cache` | What AWS copies to the fast storage, which costs more. Files smaller than max_bytes (131072) are copied, 0 copies none, and bigger ones are read from the bucket. load_on is folder (default, all small files when a folder is opened) or file (only a file that is read). Copies that nobody reads for unused_days (30) go away; the file stays in the bucket. folders sets max_bytes and load_on for up to 9 folders below prefix, such as { "hot/" = { max_bytes = 1048576 } }. | `object({...})` | `{}` | No |
| `access_points` | Entrances for apps, by a label: each sees only path (default /<label>) and works as user uid and group gid (1000), whoever connects. AWS makes the folder with this owner and permissions (0755) only when it does not exist: a folder that is already in the bucket keeps its owner, mostly root. Lambda needs an access point. A change makes a new access point and keeps the files. | `map(object({...}))` | `{}` | No |
| `clients` | Rights for IAM roles in the policy of the file system, by a label: role_arns, write (true), root (false), which may change every file, and access_points, labels of access_points. With access_points the roles are refused at every other entrance. Roles of other accounts need an entry here. **It does not lock out other roles of this account** that have s3files:ClientMount in their own rights: use blocked_role_arns for those. | `map(object({...}))` | `{}` | No |
| `blocked_role_arns` | IAM roles that may never use the files, also when their own rights allow it. | `list(string)` | `[]` | No |
| `sync_role` | Role with which AWS copies between the bucket and the file system. The module creates one. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the created role. Another role makes a new file system. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys: import_failures and export_failures (1 file), import_late and export_late (3600 seconds), lost_files (1 file after a conflict) and stored_bytes (1000000000000 bytes on the fast storage). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the file system, fs-..., for the mount command. Ready when the entrances and the policy are. | No |
| `arn` | ARN of the file system, for the volume of a container and for policies of roles. Ready when the entrances and the policy are. | No |
| `mount_target_ids` | Zone name to the ID of its entrance. | No |
| `access_point_ids` | Label of each access point to its ID, for the mount command. | No |
| `access_point_arns` | Label of each access point to its ARN, for file_system of compute/lambda. Ready when the entrances and the policy are. | No |
| `reader_policy_json` | IAM policy for a role that mounts the files and reads them, also big files directly from the bucket. Attach it with inline_policies of security/iam/role. | No |
| `writer_policy_json` | IAM policy for a role that mounts, reads and writes the files. It includes what reader_policy_json allows. | No |
| `sync_role_arn` | ARN of the role with which AWS copies between bucket and file system. A bucket policy or key policy that names roles must allow it. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| The first apply says that the role has no access or cannot be assumed | IAM needs some seconds | Apply again |
| `FileSystemHasPendingExport` or `data pending export` on a destroy | Changes are not in the bucket yet | Stop the apps, wait some minutes and destroy again |
| The create fails with a warning about the bucket | About 12 million objects or more | A smaller `prefix`, or `accept_large_bucket = true` |
| The status is `MISCONFIGURED` | The role cannot use the bucket or a key | Correct the rights soon. After 60 days some files can stay different for good |
| Mount says "Access denied" | The role has no `s3files:ClientMount`, or `clients` allows it only at another access point | [Who may use the files](#who-may-use-the-files) |
| Mount runs into a timeout | Port 2049 is closed, or the zone has no entrance | `security_group_ids`, `subnets` |
| Reading works, writing does not | The folder belongs to root, or the role has no `s3files:ClientWrite` | [Who may use the files](#who-may-use-the-files) |
| A provider error about unknown values of an entrance | An open [bug](https://github.com/hashicorp/terraform-provider-aws/issues/49204) of the provider | The entrance exists. Run a plan and look at the issue |

[Quotas](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-quotas.html): 1,000 file systems in an account (can be raised), one VPC for a file system, 25,000 connections, and 1,024 bytes for the whole path of a file.

### Sandbox test

`tests/sandbox` makes a key, a bucket and a file system with an entrance, an access point and alarms, then changes its policy. How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var` for `sandbox_zone`, `sandbox_subnet_id`, `sandbox_security_group_id` and `sandbox_principal_arn`, an IAM role.
- The key stays in "Pending deletion" for 7 days.
- It mounts nothing, so it does not test the rights of clients.

## AWS References

- What it is: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files.html
- Role, client and security groups: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-prereq-policies.html
- How files stay the same: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-synchronization.html
- Rules for the fast storage: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-synchronization-customizing.html
- Access points and policies: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-access-point-policy-examples.html
- With and without a VPC: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-networking.html
- Metrics: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-monitoring-cloudwatch.html
