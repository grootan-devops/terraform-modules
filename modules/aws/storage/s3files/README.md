# AWS S3 Files Module

Creates one Amazon S3 Files file system linked to a caller-owned general purpose bucket (or a
prefix in it), encrypted with the caller's customer managed KMS key. It creates the service role
S3 Files assumes to synchronize with the bucket (through `security/iam/role`), the mount targets,
the access points, an authoritative file system policy built from `clients`, an optional
synchronization override, and the file system alarms (through `observability/cloudwatch/alarm`,
off by default). It outputs identity policies for the roles that mount the file system.

Validated against Terraform 1.16.0 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
client compute (EC2, ECS, EKS, Lambda)  role in clients + client_policy_json attached by the caller
        |  NFS 4.1/4.2 over TLS, TCP 2049 (mount helper)        |  direct large reads (s3:GetObject)
        v                                                        v
aws_s3files_mount_target.this[key]  (one per subnet and AZ)     caller bucket (bucket_arn, prefix)
        |                                                        ^
        v                                                        |  import / export, EventBridge rules
+-------------------------------------------------------------+  |  DO-NOT-DELETE-S3-Files*
| aws_s3files_file_system.this  Name <application>-<env>-<name> |--+
|   kms_key_id = kms_key_arn   role_arn = module.service_role   |
|   aws_s3files_access_point.this[key]                         |
|   aws_s3files_file_system_policy.this   (from clients)       |
|   aws_s3files_synchronization_configuration.this (opt-in)    |
+-------------------------------------------------------------+
CloudWatch alarms export_failures, import_failures, lost_and_found_files (module.alarms, off by default)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_s3files_file_system.this` | Owned | Always created. `Name` tag `<application>-<environment>-<name>`. |
| `module.service_role` (`security/iam/role`) | Owned child | Always created, because the service needs it. Role name `<application>-<environment>-<name>-s3files` (hashed above 64 characters). One inline policy `s3files-bucket-sync`. |
| `aws_s3files_mount_target.this` | Owned | One per `network.mount_targets` entry. None when the map is empty (S3 Files Endpoints only). |
| `aws_s3files_access_point.this` | Owned | One per `access_points` entry. `Name` tag `<rendered>-<key>`. |
| `aws_s3files_file_system_policy.this` | Owned | Always created, because `clients` is required. Authoritative. |
| `aws_s3files_synchronization_configuration.this` | Owned | Only with `synchronization.create = true`. |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned child | Only with `alarms.create = true`. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current` | Read | The inline key check (standard 03 section 3.3). |
| `data.aws_partition.current`, `data.aws_region.current`, `data.aws_s3_bucket.this`, `data.aws_subnet.mount_target` | Read | ARNs, partition and Region checks, bucket Region, and the subnet VPC, AZ and IPv6 checks. |
| Bucket, its versioning, encryption, policy and notifications | Referenced | Created by `storage/s3`. This module sees only `bucket_arn`. |
| KMS keys and key policies | Referenced | Created by the caller with `security/kms`. This module creates no key, alias, grant or key policy. |
| VPC, subnets, security groups, client roles | Referenced | The module attaches nothing to any role and creates no security group. |

Out of scope: the bucket and its settings, KMS keys, VPC resources, security groups, attaching
policies to client roles, S3 Files Endpoints (IAM only, no resource), and AWS Backup (see Backup,
Recovery and High Availability).

### Security & Compliance Guardrails

- **Encryption at rest.** The file system is always encrypted with the customer managed key in
  `kms_key_arn`; there is no SSE-S3 or AWS owned key fallback. The key must be enabled, customer
  managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, in the caller's account (postconditions on
  `data.aws_kms_key.this`) and in the file system's Region (precondition; S3 Files needs the key in
  the file system's Region). Only the key ARN is accepted, because the provider's `kms_key_id` takes
  an ARN; the module passes the ARN read back from the key. The symmetric-only rule is from the KMS
  service-integration guidance and is sandbox-pending for S3 Files.
- **Encryption in transit.** The mount helper always uses TLS. The file system policy has no
  TLS-only deny, because S3 Files does not document `aws:SecureTransport` for client actions
  (sandbox-pending).
- **Client access.** `clients` is required and non-empty, so the file system always has a policy.
  Each client gets one Allow with only the actions of its level; `root` must be asked for by name.
  A client bound to an access point also gets a Deny on every client action through any other path.
  No statement uses a `*` principal. No default deny statement is added. Without a file system
  policy any role whose identity policy allows `s3files:ClientMount` could mount every access point;
  an Allow in either the identity policy or the file system policy is enough for S3 Files.
- **Endpoint access** (from outside the VPC) is opt-in per client (`endpoint_access`).
- **Service role (least privilege).** It follows the AWS prerequisites example, with these
  narrowings: object actions only on `<bucket>/<prefix>*`, KMS use only on `bucket_kms_key_arns` and
  only through S3 for this bucket, and EventBridge ARNs scoped to the caller's Region and account.
  The trust policy allows only `elasticfilesystem.amazonaws.com` with `aws:SourceAccount` = your
  account and `aws:SourceArn` like `arn:<partition>:s3files:<region>:<account>:file-system/*`.
  `permissions_boundary_arn` is passed to the role.
- **Wildcards (standard 03 section 3.4).** Named cases, all from the AWS example:
  - Actions `s3:DeleteObject*`, `s3:GetObject*`, `s3:List*`, `s3:PutObject*` on the objects, because
    S3 Files uses the versioned variants of those actions.
  - Resource `rule/DO-NOT-DELETE-S3-Files*` for the EventBridge rules S3 Files creates (names are
    generated), and `rule/*` in this Region and account for the EventBridge read actions.
  - `file-system/*` in the trust condition, because the file system ID does not exist when the role
    is created.
  - Object resources `<bucket>/<prefix>*`, and the same pattern in the KMS encryption-context
    condition.
- **No public exposure.** There is no public endpoint; access needs an IAM allow and NFS reachability.
- **No guardrails.** No SCP, RCP or deny-ban is created.
- **Logs.** `efs-utils` writes object key names to `/var/log/amazon/efs` on clients; restrict that
  directory (`chmod 700`) if key names are sensitive.
- AWS reference: [S3 Files IAM](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-security-iam.html),
  [S3 Files best practices](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-best-practices.html).

#### Caller key policy statements

The caller adds these when it creates the keys with `security/kms`. `Resource` is `"*"` inside a
key policy, as in the AWS examples.

| # | Key | Principal | Actions | Conditions | When |
| --- | --- | --- | --- | --- | --- |
| KP1 | `kms_key_arn` | The principal that runs Terraform, and S3 Files (`elasticfilesystem.amazonaws.com`) | `kms:Decrypt`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:CreateGrant`, `kms:DescribeKey` | Not documented by AWS; `aws:SourceAccount` = your account is the suggested scope (sandbox-pending) | Always |
| KP2 | each `bucket_kms_key_arns` key | The service role (`role_arn` output) | `kms:GenerateDataKey`, `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo` | `kms:ViaService` = `s3.<region>.amazonaws.com`; `kms:EncryptionContext:aws:s3:arn` like the bucket ARN and `<bucket>/<prefix>*` | SSE-KMS bucket |

- KP2 needs no key-policy edit for a key in the same account: the root statement of `security/kms`
  delegates to IAM, and the service role's inline policy already grants these actions. Naming the
  module's role in the key policy of a key the same stack creates makes a dependency cycle; avoid it.
- The KMS actions above are the required ones on the
  [S3 Files encryption page](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-encryption.html).
- A disabled, deleted or revoked key makes the file system inaccessible. Keep the key enabled.
- Whether a client role needs `kms:Decrypt` on an SSE-KMS bucket key for direct reads is not
  confirmed; `client_policy_json` does not include it (sandbox-pending).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input; the calling stack owns the provider and
the Region. Unit tests use `mock_provider` and `state_key`, and were run with Terraform 1.16.0.

| Child module | Purpose |
| --- | --- |
| `security/iam/role` | The service role S3 Files assumes. |
| `observability/cloudwatch/alarm` | The `export_failures`, `import_failures` and `lost_and_found_files` alarms. |

## Usage Examples

### Minimal Working Example

```hcl
module "shared_files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3files?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "shared"
  kms_key_arn = module.kms.arn
  bucket_arn  = module.shared_bucket.arn

  network = {
    security_group_ids = [aws_security_group.files.id]
    mount_targets = {
      a = {
        subnet_id = module.vpc.subnet_ids["private"][0]
      }
    }
  }

  clients = {
    app = {
      role_arn = module.app_role.arn
    }
  }
}
```

`clients` is required, so the minimal example has seven inputs. `ha.multi_az` defaults to `false`,
so one subnet is enough.

### Complete Production Example

```hcl
module "datasets_files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3files?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "datasets"
  kms_key_arn         = module.kms.arn
  bucket_arn          = module.datasets_bucket.arn
  bucket_kms_key_arns = [module.bucket_kms.arn]

  file_system = {
    prefix = "datasets/"
  }

  ha = {
    multi_az = true
  }

  network = {
    security_group_ids = [aws_security_group.files.id]
    mount_targets = {
      az1 = {
        subnet_id = module.vpc.subnet_ids["private"][0]
      }
      az2 = {
        subnet_id = module.vpc.subnet_ids["private"][1]
      }
    }
  }

  access_points = {
    training = {
      posix_user = {
        uid = 1001
        gid = 1001
      }
      root_directory = {
        path = "/training"
        creation_permissions = {
          owner_uid   = 1001
          owner_gid   = 1001
          permissions = "0750"
        }
      }
    }
  }

  clients = {
    trainer = {
      role_arn         = module.trainer_role.arn
      access           = "write"
      access_point_key = "training"
    }
    analyst = {
      role_arn        = module.analyst_role.arn
      endpoint_access = true
    }
  }

  synchronization = {
    create = true
    import_rules = [
      {
        prefix = ""
      },
      {
        prefix         = "archive/"
        size_less_than = 0
        trigger        = "ON_FILE_ACCESS"
      },
    ]
    expiration_days_after_last_access = 7
  }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"

  alarms = {
    create        = true
    sns_topic_arn = module.alerts_topic.arn
  }

  tags = {
    Team = "ml"
  }
}
```

Attach `module.datasets_files.client_policy_json["write"]` to the trainer role and `["read"]` to
the analyst role in their own role modules; the analyst also needs `s3files:CreateMountSession` and
`s3files-endpoint:ClientMount` in its identity policy for endpoint access. Runnable copies are in
`examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. First part of the rendered name and the `Application` tag. `^[A-Za-z0-9_-]+$`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only; no default depends on it. | `string` | **Required** | Yes |
| `name` | Name part. Same characters as `application`. The rendered name `<application>-<environment>-<name>` is validated, not truncated: at most 234 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN of the customer managed key that encrypts the file system. Key IDs and aliases are rejected. Same Region as the file system. Not nullable. | `string` | **Required** | Yes |
| `bucket_arn` | General purpose bucket ARN (`arn:<partition>:s3:::<bucket>`), not an object ARN. Same account and Region. Not nullable. | `string` | **Required** | Yes |
| `clients` | Roles allowed to mount, keyed by statement key. Required and non-empty. See the `clients` table. | `map(object({...}))` | **Required** | Yes |
| `bucket_kms_key_arns` | KMS key ARNs that encrypt the bucket's objects (SSE-KMS). Empty means SSE-S3 and no KMS statement on the role. | `list(string)` | `[]` | No |
| `file_system` | `prefix` (`null`, the whole bucket; otherwise 1 to 1024 characters ending in `/`) and `accept_bucket_warning` (`false`). | `object({...})` | `{}` | No |
| `network` | `security_group_ids` (`[]`, at most 5) and `mount_targets` (`{}`). See the `network.mount_targets` table. | `object({...})` | `{}` | No |
| `ha` | `multi_az` (`false`). When `true`, at least two mount targets in different Availability Zones. | `object({...})` | `{}` | No |
| `access_points` | Access points keyed by stable key. See the `access_points` table. | `map(object({...}))` | `{}` | No |
| `synchronization` | `create` (`false`), `import_rules` (one root rule), `expiration_days_after_last_access` (`30`). See the table below. | `object({...})` | `{}` | No |
| `permissions_boundary_arn` | IAM policy ARN set as the service role's permissions boundary. | `string` | `null` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). Keys: `export_failures`, `import_failures`, `lost_and_found_files`. | `object({...})` | `{}` | No |
| `tags` | Caller tags, merged under the four mandatory tags. At most 46; IAM tag characters; no `aws:` prefix. | `map(string)` | `{}` | No |

`clients` entry (keys match `^[A-Za-z][A-Za-z0-9]{0,63}$`; Sid `Client<key>`):

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `role_arn` | `string` | Required | An IAM role ARN; `*` and non-role ARNs are rejected. Roles in other accounts are allowed. |
| `access` | `string` | `"read"` | `read` (`s3files:ClientMount`), `write` (adds `s3files:ClientWrite`), `root` (adds `s3files:ClientRootAccess`). |
| `access_point_key` | `string` | `null` | A key of `access_points`. Adds `StringEquals s3files:AccessPointArn` to the Allow and a `DenyClient<key>` statement with `StringNotEquals` on every client action. |
| `endpoint_access` | `bool` | `false` | Adds the matching `s3files-endpoint:Client*` actions for access through S3 Files Endpoints. |

`network.mount_targets` entry (keys: 1 to 64 letters, digits, `-` or `_`):

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `subnet_id` | `string` | Required | `^subnet-[0-9a-f]{8,40}$`. One target per subnet and per Availability Zone, all in one VPC. Changing it recreates the target. |
| `security_group_ids` | `list(string)` | `null` | Replaces `network.security_group_ids` for this target. 1 to 5 `sg-` IDs in effect; the VPC default group is never used. |
| `ip_address_type` | `string` | `null` | `IPV4_ONLY`, `IPV6_ONLY` or `DUAL_STACK`. IPv6 types need a subnet with an IPv6 CIDR block. |
| `ipv4_address` | `string` | `null` | Dotted IPv4. Not with `IPV6_ONLY`. |
| `ipv6_address` | `string` | `null` | Only with `IPV6_ONLY` or `DUAL_STACK`. |

`access_points` entry (keys: 1 to 64 letters, digits, `-` or `_`; `Name` tag `<rendered>-<key>` at most 256 characters). Every field recreates the access point when changed:

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `posix_user.uid`, `posix_user.gid` | `number` | Required | Whole numbers 0 to 4294967295. |
| `posix_user.secondary_gids` | `set(number)` | `null` | At most 16, each 0 to 4294967295. |
| `root_directory.path` | `string` | `null` | `/` or 1 to 4 components `/<name>`, at most 100 characters; a component does not start with `.` and has no `$ # < > ; & ? { } ^ * /`, backtick, pipe or newline. |
| `root_directory.creation_permissions` | `object({ owner_uid = number, owner_gid = number, permissions = string })` | `null` | `permissions` of 3 or 4 octal digits; owner IDs 0 to 4294967295. |

`synchronization` fields:

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `create` | `bool` | `false` | `true` writes the configuration below. |
| `import_rules` | `list(object({ prefix = string, size_less_than = optional(number, 131072), trigger = optional(string, "ON_DIRECTORY_FIRST_ACCESS") }))` | One rule: `""`, `131072`, `ON_DIRECTORY_FIRST_ACCESS` | 1 to 10 rules; exactly one root rule `""`; other prefixes unique and ending in `/`; `size_less_than` 0 to 52673613135872; `trigger` `ON_DIRECTORY_FIRST_ACCESS` or `ON_FILE_ACCESS`. |
| `expiration_days_after_last_access` | `number` | `30` | 1 to 365. |

Plan-time checks that combine inputs or read data sources:

| Rule | Fails on |
| --- | --- |
| `ha.multi_az = true` needs at least two mount targets | `ha` |
| Each mount target has 1 to 5 security groups in effect | `network` |
| One mount target per subnet | `network` |
| `ipv4_address` not with `IPV6_ONLY`; `ipv6_address` only with `IPV6_ONLY` or `DUAL_STACK` (stricter than documented) | `network` |
| `access_point_key` names an existing access point | `clients` |
| Access point `Name` tag at most 256 characters | `access_points` |
| `bucket_arn`, `kms_key_arn` and `bucket_kms_key_arns` in the current partition | `aws_s3files_file_system.this` precondition |
| `kms_key_arn` and `bucket_kms_key_arns` in the file system's Region | `aws_s3files_file_system.this` precondition |
| Bucket in the file system's Region (`data.aws_s3_bucket`) | `aws_s3files_file_system.this` precondition |
| All mount target subnets in one VPC; at most one per Availability Zone; IPv6 CIDR block for IPv6 types | `aws_s3files_mount_target.this` precondition |
| Rendered file system policy at most 20000 characters | `aws_s3files_file_system_policy.this` precondition |

Checks that read subnet IDs, or the file system ARN, that are unknown at plan run during apply
instead. With `ha.multi_az`, two mount targets in two Availability Zones follow from the first and
the one-per-AZ rule.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | File system ID (`fs-...`). | No |
| `arn` | File system ARN. | No |
| `name` | File system name, `<application>-<environment>-<name>` (the `Name` tag). | No |
| `kms_key_arn` | ARN of the key that encrypts the file system, read back from the key. Never null. | No |
| `role_arn` | ARN of the service role. Do not modify it; the bucket policy and SCPs must not deny it. | No |
| `mount_target_ids` | Map of mount target key to ID. `{}` when none. | No |
| `access_point_ids` | Map of access point key to ID. `{}` when none. | No |
| `access_point_arns` | Map of access point key to ARN. `{}` when none. | No |
| `client_policy_json` | Map of `read`, `write`, `root` to an identity policy JSON: the level's client actions on the file system, `s3:GetObject` and `s3:GetObjectVersion` on `<bucket>/<prefix>*`, and `s3:ListBucket` on the bucket. | No |
| `alarm_arns` | Map of alarm key to alarm ARN. `{}` when alarms are off. | No |

Outputs read only the file system, the access points, the mount targets, the role and the key,
never the file system policy. There is no `endpoint` output: clients mount by file system ID.

## Alarms

Alarms are off by default. `alarms.create = true` creates them, `alarms.disabled` skips a key and
`alarms.thresholds` overrides a threshold. With alarms on and `alarms.sns_topic_arn` null, a `check`
block warns that the alarms notify no one. Every alarm uses namespace `AWS/S3/Files`, dimension
`FileSystemId` = the file system ID, statistic `Sum`, period 300 seconds, 1 evaluation period,
`GreaterThanOrEqualToThreshold` and `treat_missing_data = notBreaching` (sandbox-pending: whether
zero values are published).

| Key | Metric | Default threshold | What to do |
| --- | --- | --- | --- |
| `export_failures` | `ExportFailures` | 1 | Files failed export and will not be retried. Check the service role, the bucket policy, the bucket key policy and the 1024-byte key limit; rewrite the files. |
| `import_failures` | `ImportFailures` | 1 | Objects failed import after retries. Check the service role, the bucket policy, the bucket key policy, archive storage classes and key names that are not POSIX paths. |
| `lost_and_found_files` | `LostAndFoundFiles` | 1 | A conflicting bucket change moved files to `.s3files-lost+found-<file system id>`. Recover them and keep one writer per path. |

Alarm names are `<application>-<environment>-<name>-<key>` and carry the caller `tags`. Metric
names are from the [S3 Files CloudWatch metrics page](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-monitoring-cloudwatch.html).
`PendingExports`, `ExportAge` and `ImportAge` are published too but not alarmed, because AWS gives no
threshold guidance for them; watch `PendingExports` before a destroy or recreation. Mount targets
and access points publish no metrics of their own.

## Clients

- Attach `client_policy_json[<level>]` to each client role in that role's own module. The module
  never attaches a policy to a role.
- An in-account role is allowed by either its identity policy or the file system policy; the file
  system policy alone also covers cross-account roles, which additionally need the identity policy
  in their own account.
- Security groups (caller-owned): the compute group allows outbound TCP 2049 to the mount target
  group; the mount target group allows inbound TCP 2049 from the compute group.
- Endpoint access: set `endpoint_access = true` and add `s3files:CreateMountSession` and the
  matching `s3files-endpoint:Client*` actions to the client's identity policy.
- Clients need `amazon-efs-utils` 3.0.0 or later.

## Bucket prerequisites

The module cannot read these from the ARN, so the caller guarantees them (`storage/s3` enables
versioning):

- A general purpose bucket in the file system's account and Region, with S3 Versioning enabled.
- SSE-S3 or SSE-KMS encryption. With SSE-KMS, list the keys in `bucket_kms_key_arns`.
- The bucket policy and any SCP must not deny the service role or the client roles.
- S3 Files creates EventBridge rules named `DO-NOT-DELETE-S3-Files*` and relies on bucket events.
  Do not modify or delete them.
- Objects in Glacier Flexible Retrieval, Deep Archive or Intelligent-Tiering archive tiers are not
  readable through the file system.

## Backup, Recovery and High Availability

- **Backup.** AWS Backup is out of scope for now: the AWS Backup support pages do not list S3 Files,
  so the module creates no vault or plan (standard 03 section 3.2 exemption; to revisit).
- **Recovery.** The bucket is the source of truth and keeps every version (versioning). To recover,
  recreate the file system on the same bucket and prefix; data not yet exported is lost, so watch
  `PendingExports`. Files moved to lost and found are not copied to the bucket.
- **High availability.** `ha.multi_az` defaults to `false`: one mount target is enough to start.
  AWS recommends a mount target in every Availability Zone your compute uses, to keep a local path
  and avoid cross-AZ traffic; set `ha.multi_az = true` with one mount target per AZ. Data written to
  the file system is stored across several Availability Zones in the Region.

## Quotas and Limits

| Limit | Value | Source |
| --- | --- | --- |
| File systems per account | 1,000 (adjustable) | [S3 Files quotas](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-quotas.html) |
| Access points per file system | 25,000 | Same |
| Mount targets per file system per AZ | 1 | Same |
| Security groups per mount target | 5 | Same |
| VPCs per file system | 1 | Same |
| File system policy | 20,000 characters | Same |
| Import rules | 1 to 10 | [Customizing synchronization](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-synchronization-customizing.html) |
| Tags | 50 per resource; the module takes at most 46 caller tags | Standard 12 |

Account quotas are not checked at plan time.

## Lifecycle and Known Caveats

- **Recreation.** `bucket_arn`, `kms_key_arn`, `file_system.prefix` and the service role ARN force a
  new file system, and with it new mount targets, access points, policy and synchronization
  configuration. Clients lose their mounts and unexported changes are lost.
- **Destroy.** The provider never sends a force delete. Destroy fails while mounts exist or data is
  pending export; unmount clients and wait for `PendingExports` to reach 0.
- **Synchronization override.** Removing it (or setting `create = false`) does not delete the
  configuration: the provider resets it to one root rule (`ON_DIRECTORY_FIRST_ACCESS`, 131072 bytes)
  and 365 days of expiration, which differs from the AWS default of 30 days.
- **Authoritative policy.** Statements added outside Terraform are removed on the next apply. Policy
  changes take several minutes to apply. A wrong Deny can lock clients out.
- **Status.** A file system can be created in the `misconfigured` state. A `check` warns when the
  status is not `available` but does not block, so the fixing apply can run. On a first plan the
  check reports that its result is known only after apply.
- **IAM eventual consistency.** The file system waits for the whole role module, but a new role can
  take minutes to propagate. If create fails because S3 Files cannot assume the role, apply again.
- **Mount target addresses.** The provider updates only security groups in place; it does not
  replace a mount target when `ip_address_type`, `ipv4_address` or `ipv6_address` changes. Recreate
  the mount target (change its key) to change them.
- **Access points** are immutable: any change recreates them with a new ARN.
- **Conflicts.** Concurrent changes to the same file in the bucket and the file system move the
  file system copy to lost and found; the bucket wins.
- **Cost.** `ON_DIRECTORY_FIRST_ACCESS` with a high `size_less_than`, and renames of large
  directories, increase metered writes. `accept_bucket_warning` stays `false` unless the warning is
  understood.

## Sandbox-pending decisions

These follow the spec's choice and are confirmed in the sandbox before release:

| Item | Current choice |
| --- | --- |
| Coexistence of S3 Files bucket events with `aws_s3_bucket_notification` in `storage/s3` | Not handled; assume the bucket notification resource does not remove S3 Files' configuration. |
| KMS key spec and KP1 principal and conditions | `SYMMETRIC_DEFAULT` only; KP1 for the applying principal and `elasticfilesystem.amazonaws.com`, conditions not documented. |
| Client `kms:Decrypt` on SSE-KMS bucket keys for direct reads | Not in `client_policy_json`. |
| TLS-only deny in the file system policy | None; TLS comes from the mount helper. |
| Access point Deny operator | `StringNotEquals` on `s3files:AccessPointArn` (the IAM page lists the key as a string key). |
| Service role narrowing (prefix, Region and account scoped EventBridge ARNs), cross-account buckets | Narrowed as above; same-account bucket only (`aws:ResourceAccount`). |
| Address rules (V7) | Stricter than documented. |
| Root path pattern (V10) | RE2 equivalent of the AWS lookahead pattern; `creation_permissions` without `path` is allowed. |
| Alarm settings | `Sum`, 300 s, `notBreaching`; no age or pending-export alarms. |
| Status gate | Warning only (`check`). |
| Synchronization root rule | `""` (relative to the file system); the provider's reset uses the file system prefix. |
| Partitions | ARNs are partition-aware; S3 Files availability outside `aws` is not documented. |
| AWS Backup | Out of scope until AWS documents support. |

## References

- Provider docs (v6.75.0): `s3files_file_system`, `s3files_mount_target`, `s3files_access_point`,
  `s3files_file_system_policy`, `s3files_synchronization_configuration`; data sources `kms_key`,
  `caller_identity`, `partition`, `region`, `s3_bucket`, `subnet`.
- [Working with S3 Files](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files.html)
- [Prerequisites (service role, client role, security groups)](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-prereq-policies.html)
- [How S3 Files works with IAM](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-security-iam.html)
- [Permissions for S3 Files Endpoints](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-networking-endpoint-permissions.html)
- [Encryption](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-encryption.html)
- [Customizing synchronization](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-synchronization-customizing.html)
- [CloudWatch metrics](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-monitoring-cloudwatch.html)
- [Quotas](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-quotas.html)
- [Best practices](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-best-practices.html)
- [Service Authorization Reference: S3 Files](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazons3files.html)
  and [S3 Files Endpoint](https://docs.aws.amazon.com/service-authorization/latest/reference/list_s3files-endpoint.html)
