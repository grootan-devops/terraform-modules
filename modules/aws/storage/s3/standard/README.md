# AWS S3 Module

Creates one S3 bucket and everything that is set on it: encryption, access, clean-up, copies, messages and logs.

A normal bucket needs only `application`, `environment`, `name` and `kms_key_arn`. It is then private, encrypted with your
key and reachable only by HTTPS. Old versions of files stay for 30 days.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for each kind of data: uploads, exports, logs |
| Price while idle | Storage only |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `access_points[*].allow[*].principal_arns` | `security/iam/role` `arn` | Who may use this entrance |
| `access_grants.grants[*].principal_arn` | `security/iam/role` `arn` | Who gets this folder |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the files |
| `access_points[*].vpc.id` | `network/vpc` `id` | An entrance only for this network |
| `access_grants.instance_arn` | `account-settings/s3` `access_grants_instance_arn` | Folders for people and groups |
| `notifications.queues[*].arn` | `integration/sqs` `ready_arn` | A message for each new file |
| `notifications.topics[*].arn` | `integration/sns` `ready_arn` | The same, for several receivers |
| `notifications.functions[*].arn` | `compute/lambda` `alias_arn` | Runs code for each new file |
| `replication[*].bucket_arn` | `storage/s3/standard` `ready` | A copy in another Region or account |
| `replication_sources[*].role_arn` | `storage/s3/standard` `replication_role_arn` | On the target of a copy: who may write |
| `access_logs.bucket.name` | `storage/s3/standard` `ready` | A log of each request |
| `backup.plan_id` | `storage/backup` `plan_ids` | Backups that nobody can delete |
| `backup.role_arn` | `storage/backup` `role_arn` | The role for these backups. `storage/backup` needs `include_s3 = true` |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a failed copy |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | 25 inputs of other modules, such as `account-settings/s3` `storage_lens[*].export.bucket.arn`, `ai/knowledge-base` `data_sources[*].connector.certificate.bucket_arn`, `ai/knowledge-base` `data_sources[*].s3.bucket_arn`, `ai/knowledge-base` `data_sources[*].transformation.bucket_arn`, `ai/knowledge-base` `image_storage.bucket_arn`, `analytics/athena` `access.buckets[*].arn`, `analytics/firehose` `bucket.arn`, `analytics/glue` `jobs[*].access.read_s3`. All are in `catalog.json` |
| `bucket_regional_domain_name` | `network/cloudfront` `origins[*].domain_name` |
| `id` | `account-settings/ssm` `session_manager.output.bucket_name`, `security/ssm/node-management` `maintenance_windows[*].tasks[*].output.bucket_name`, `security/ssm/patching` `patching.output.bucket_name` |
| `name` | 14 inputs of other modules, such as `analytics/opensearch/domain` `packages[*].bucket`, `analytics/pipeline` `triggers[*].s3.bucket`, `compute/batch` `events[*].pattern`, `compute/lambda` `code.s3.bucket`, `database/dynamodb` `import_from_s3.bucket`, `network/arc` `region_switch_plans[*].report.bucket_name`, `network/load-balancer` `trust_stores[*].bucket`, `observability/cloudwatch/website-monitoring` `artifact_bucket`. All are in `catalog.json` |
| `reader_policy_json` | `ai/agentcore/agent` `inline_policies`, `compute/lambda-microvm` `execution_role.inline_policies`, `security/iam/group` `inline_policies[*].json`, `security/iam/user` `inline_policies[*].json` |
| `ready` | 24 inputs of other modules, such as `account-settings/bedrock` `invocation_logs.large_data_bucket.name`, `account-settings/bedrock` `invocation_logs.s3_bucket.name`, `account-settings/sns` `usage_report_bucket_name`, `analytics/athena` `results.bucket_arn`, `compute/lambda-microvm` `code.bucket`, `compute/lambda-web` `revisions[*].code.bucket`, `network/cloudfront` `logs.bucket.arn`, `network/global-accelerator` `flow_logs.s3_bucket`. All are in `catalog.json` |
| `replication_role_arn` | `storage/s3/standard` `replication_sources[*].role_arn` |
| `writer_policy_json` | `compute/batch` `job_definitions[*].inline_policies`, `compute/ec2` `inline_policies`, `compute/ecs` `services[*].inline_policies`, `compute/eks` `apps[*].inline_policies`, `compute/lambda` `inline_policies`, `compute/lambda-web` `execution_role.inline_policies`, `security/iam/role` `inline_policies[*].json` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `force_destroy` | `true` | `false` | `false` | `false` |
| `retention.delete_old_versions_after_days` | `7` | `30` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

Public access stays blocked, and versions stay on, in every environment. Add `backup` for data that you cannot make again, in every environment: it is the only way back to any second. The days are `keep_days` of the plan, fewer in dev. In prod add `replication` when the data must survive a lost Region.

## Architecture & Managed Resources

```mermaid
flowchart LR
  app[Apps] -->|HTTPS| bucket[aws_s3_bucket.this]
  app -->|access_points| point[aws_s3_access_point.this] --> bucket
  aws[AWS services] -->|log_delivery| bucket
  key[KMS key of the caller] -->|kms_key_arn| bucket
  bucket -->|replication| copy[Bucket in any Region or account]
  role[module.replication_role] --> copy
  bucket -->|notifications| target[EventBridge, SQS, SNS, Lambda]
  bucket -->|access_logs| logs[Log group or log bucket]
  bucket -->|inventories| list[Bucket with file lists]
  plan[AWS Backup plan of the caller] -->|backup| bucket
  bucket --> alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_s3_bucket.this` | Always | `application`, `environment`, `name`, `bucket_name`, `bucket_namespace` |
| `aws_s3_bucket_ownership_controls.this` | Always: ACLs are off | Nothing |
| `aws_s3_bucket_public_access_block.this` | Always | `public_read` |
| `aws_s3_bucket_server_side_encryption_configuration.this` | Always | `encryption`, `kms_key_arn` |
| `aws_s3_bucket_versioning.this` | Always | `versioning` |
| `aws_s3_bucket_policy.this` | Always | `min_tls_version`, `policy_statements`, `log_delivery`, `public_read`, `replication_sources`, `access_points`, `access_point_accounts` |
| `aws_s3_bucket_lifecycle_configuration.this[0]` | By default | `retention`, `lifecycle_rules` |
| `aws_s3_bucket_intelligent_tiering_configuration.this["<label>"]` | When asked | `archive_tiers` |
| `aws_s3_bucket_object_lock_configuration.this[0]` | When asked | `object_lock` |
| `aws_s3_bucket_replication_configuration.this[0]`, `module.replication_role[0]` | When asked | `replication`, `replication_role` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_s3_bucket_notification.this[0]`, `aws_lambda_permission.this["<label>"]` | When asked | `notifications`, `alerts`, `backup` |
| `module.access_log_group[0]`, `aws_cloudwatch_log_delivery*.access_logs[0]` | When asked | `access_logs.create` |
| `aws_s3_bucket_logging.this[0]` | When asked | `access_logs.bucket` |
| `aws_s3control_access_grants_location.this[0]`, `aws_s3control_access_grant.this["<label>"]` | When asked | `access_grants` |
| `module.access_grants_role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | With `access_grants`, without its `role` | `access_grants` |
| `aws_s3_access_point.this["<label>"]`, `aws_s3control_access_point_policy.this["<label>"]` | When asked | `access_points` |
| `aws_s3_bucket_cors_configuration.this[0]` | When asked | `cors_rules` |
| `aws_s3_object.this["<path>"]` | One for each entry | `files` |
| `aws_s3_bucket_inventory.this["<label>"]` | When asked | `inventories` |
| `aws_s3_bucket_accelerate_configuration.this[0]`, `aws_s3_bucket_abac.this[0]` | When asked | `transfer_acceleration`, `abac` |
| `aws_backup_selection.this[0]` | When asked | `backup` |
| `aws_s3_bucket_metric.this[0]`, `module.alarms` | When asked | `alarms` |

### Choosing inputs

| You need | Use |
| --- | --- |
| A private bucket for an app | Only the inputs that are required |
| A bucket for logs of AWS services | [`log_delivery`](#log-buckets), `versioning = false`, `retention` |
| Files that everybody can download | [`public_read`](#public-files) with `encryption = "aws_key"` |
| A website | A private bucket and `network/cloudfront`, or `hosting/amplify` |
| Access for another account, an organization or CloudFront | [`policy_statements`](#who-gets-in) |
| Several teams in one bucket, each with own rules | [`access_points`](#access-points) |
| Folders for people and groups of the company directory | [`access_grants`](#access-grants) |
| A copy in another Region or account | [`replication`](#copies-replication) |
| Something happens when a file arrives | [`notifications`](#notifications) |
| Uploads from a web page | `cors_rules` |
| Files that nobody can delete for some time | [`object_lock`](#object-lock) |
| Small files that belong to the infrastructure | [`files`](#files-from-terraform) |
| Delete or move files after some days | [`retention`, `lifecycle_rules`](#clean-up) |

### Name of the bucket

The name is `<application>-<environment>-<name>-<account>-<region>-an`, such as `shop-prod-uploads-111122223333-us-east-1-an`.
Take it from the output `name`.

| `bucket_namespace` | Name | Meaning |
| --- | --- | --- |
| `account-regional` (default) | Ends in `-<account>-<region>-an` | Only your account can ever use this name. AWS checks it |
| `global` | Without the end | Must be free in the whole world. After a delete, anybody can take it and receive data that is still sent there |

- S3 allows 63 characters. The end takes 26 in `us-east-1` and 31 in `ap-southeast-1`, so 37 or 32 are left for you. The plan
  fails when the name is too long; nothing is shortened.
- `bucket_name` replaces `<application>-<environment>-<name>`, for services that want a fixed start. WAF needs
  `aws-waf-logs-`. With `global`, `bucket_name` is the whole name.
- Bahrain (`me-south-1`) and UAE (`me-central-1`) have only `global`.
- **A bucket keeps its name for ever**, also when you change these inputs. See [Lifecycle and recreation](#lifecycle-and-recreation).

### Encryption

| `encryption` | New files are encrypted with | `kms_key_arn` | Use it for |
| --- | --- | --- | --- |
| `customer_key` (default) | Your key (SSE-KMS), with a bucket key that lowers the KMS cost | Required | Data of your apps |
| `aws_key` | Keys that S3 owns (SSE-S3) | Leave it out | Log buckets for ALB and S3 access logs, public files |

- S3 always encrypts, so there is no `off`. SSE-C, where a client sends its own key, is blocked.
- A client may still choose another key for a file. The module does not refuse it, because some AWS services do this. To refuse
  it, add a Deny with a condition on `s3:x-amz-server-side-encryption-aws-kms-key-id` to `policy_statements`.
- Who reads files also needs `kms:Decrypt` on the key, and who writes needs `kms:GenerateDataKey`.
- A new key is used for new files only. Keep the old one.

**Key policy.** Inside your account, IAM policies are enough. AWS services and other accounts need a statement in the key:

| You use | Principal | Actions | Condition |
| --- | --- | --- | --- |
| `log_delivery` with `cloudfront`, `cloudwatch_delivery`, `global_accelerator`, `network_firewall`, `nlb`, `route53_resolver`, `vpc_flow_logs`, `waf` | `delivery.logs.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `aws:SourceAccount` |
| `log_delivery` with `cloudtrail` | `cloudtrail.amazonaws.com` | `kms:GenerateDataKey`, `kms:Decrypt`, `kms:DescribeKey` | `aws:SourceArn` of the trail. The trail needs the same key |
| `network/cloudfront` reads the files | `cloudfront.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey` for uploads | `aws:SourceArn` of the distribution |
| `log_delivery` with `config` | `config.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey` | `aws:SourceAccount` |
| `log_delivery` with `s3_inventory` | `s3.amazonaws.com` | `kms:GenerateDataKey` | `aws:SourceAccount` |
| `access_logs.create` | `logs.<region>.amazonaws.com` | As `delivery.logs.amazonaws.com` | `kms:EncryptionContext:aws:logs:arn` |
| Another account reads the files | That account | `kms:Decrypt`. A key of its own for these files, see [Share files with a partner](#share-files-with-a-partner) | `kms:ViaService` = `s3.<region>.amazonaws.com` |
| `replication` to another account | The account of the source, in the key of the **target** | `kms:Encrypt`, `kms:Decrypt` | `aws:PrincipalArn` = `replication_role_arn` |

### Clean-up

`retention` covers most buckets:

| Field | Default | Meaning |
| --- | --- | --- |
| `delete_after_days` | Never | Deletes every file. With versions, the file becomes an old version first |
| `delete_old_versions_after_days` | `30` | Deletes old versions, and the markers of deleted files. `0` keeps them forever |
| `keep_old_versions` | None | Always keeps this many old versions of each file, 1 to 100 |
| `abort_uploads_after_days` | `7` | Removes parts of uploads that never finished. `0` is off |

`lifecycle_rules` adds rules for some files. All of `prefix`, `tags`, `larger_than_bytes` and `smaller_than_bytes` must match.

```hcl
lifecycle_rules = {
  invoices = {
    prefix            = "invoices/"
    move_after_days   = { STANDARD_IA = 30, GLACIER_IR = 90 }
    delete_after_days = 3650
  }
}
```

| Storage class | Good for | Note |
| --- | --- | --- |
| `INTELLIGENT_TIERING` | You do not know how often files are read | Moves files by itself |
| `STANDARD_IA`, `ONEZONE_IA` | Read less than once a month | Only after 30 days. `ONEZONE_IA` is in one zone |
| `GLACIER_IR` | Read a few times a year, at once | Billed for at least 90 days |
| `GLACIER`, `DEEP_ARCHIVE` | Archive | Restore a file before you can read it, which takes minutes to days |

- Files below 128 KB do not move, unless the rule has `larger_than_bytes`. AWS charges for each file that moves.
- `retention` also applies to files with a rule of their own, and the earlier deletion wins. The plan stops when a rule would come too
  late. To keep some old versions longer, set `retention.delete_old_versions_after_days` to 0 and write the days in the rules.
- `archive_tiers` is only for files that are already in `INTELLIGENT_TIERING`. Files that nobody opens move to an archive, and
  must then be restored before you can read them.

### Who gets in

By default only IAM policies of your own account give access. `policy_statements` lets others in:

```hcl
policy_statements = {
  CloudFront = {
    actions           = ["s3:GetObject"]
    resource_suffixes = ["/*"]
    principals        = [{ type = "Service", identifiers = ["cloudfront.amazonaws.com"] }]
    conditions        = [{ test = "StringEquals", variable = "aws:SourceArn", values = [module.cdn.arn] }]
  }

  Organization = {
    actions    = ["s3:GetObject", "s3:ListBucket"]
    principals = [{ type = "AWS", identifiers = ["*"] }]
    conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
  }
}
```

- `resource_suffixes`: `""` is the bucket itself, for actions such as `s3:ListBucket`. `/*` is all files. The default is both.
- `*` as a principal is allowed. **Always add a condition with a fixed value**, such as `aws:PrincipalOrgID` or `aws:SourceVpce`.
  Without one, S3 sees the policy as public and refuses it.
- The outputs `bucket_policy_statements` of `security/guardduty` and `security/macie` fit here.
- Another account also needs an IAM policy for its own role, and with `customer_key` a statement in your key.

### Links for uploads and downloads

A link that your app signs (presigned URL) lets a browser or phone read or write one file for some minutes, without passing your app.

- The role of the app needs the same right as for the call itself: `reader_policy_json` for downloads, `writer_policy_json` for uploads.
- **With `customer_key` the link must use Signature Version 4.** Not every SDK does this by itself. In Python: `boto3.client("s3", config=Config(signature_version="s3v4"))`.
  In Java and .NET [set it too](https://docs.aws.amazon.com/AmazonS3/latest/userguide/specifying-kms-encryption.html).
- A link for `PUT` has no limit of size. For uploads of strangers sign a POST with `content-length-range`, which has one.
- The browser needs `cors_rules` with the address of your website. A phone app needs none.

### Share files with a partner

A company with its own account and organization reads your files. Put them into a bucket of their own with a key of its own, because the partner may read
everything that this key encrypts:

```hcl
module "shared_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "shared"

  key_policy_statements = {
    partner = {
      principals = { AWS = ["arn:aws:iam::444455556666:root"] }
      actions    = ["kms:Decrypt"]
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["s3.eu-west-1.amazonaws.com"] }]
    }
  }
}
```

And in the bucket, with `kms_key_arn = module.shared_key.arn`:

```hcl
policy_statements = {
  Partner = {
    actions    = ["s3:GetObject", "s3:ListBucket"]
    principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:root"] }]
  }
}
```

- `:root` is the whole account: its administrators choose the role. Name one role in place of it when the partner gives you its ARN.
- The partner gives its role `s3:GetObject` and `s3:ListBucket` on the bucket, and `kms:Decrypt` on the key.
- **Do this only where the partner needs it.** Test data in a lower environment must not be real data.

### Public files

`public_read = { paths = ["public/*"] }` lets everybody on the internet read these files, by HTTPS link:
`https://<bucket_regional_domain_name>/public/logo.png`.

- Reading only. Nobody can list the bucket or upload.
- It needs `encryption = "aws_key"`: a file with a KMS key cannot be read without signing in.
- **A block of the account or the organization always wins.** If `account-settings/s3` or a policy of the organization
  blocks public access, this bucket stays private, and the apply fails with `AccessDenied`. There is no exception for one
  bucket. Use `network/cloudfront` with a private bucket, or an account without the block.

### Log buckets

`log_delivery` lets AWS services write into this bucket. Each statement is limited to your account, or to
`log_source_accounts` too.

```hcl
encryption   = "aws_key"
versioning   = false
retention    = { delete_after_days = 3 }
log_delivery = ["alb", "vpc_flow_logs", "s3_access_logs"]
```

| Value | For | `customer_key` works |
| --- | --- | --- |
| `alb` | Access logs of an Application Load Balancer | **No** |
| `s3_access_logs` | Access logs of other buckets, same account and Region. Not with `object_lock` | **No** |
| `cloudtrail` | A trail of one account. An organization trail needs `policy_statements` | Yes |
| `config` | AWS Config | Yes |
| `s3_inventory` | `inventories` of other buckets in the same Region | Yes |
| `nlb`, `vpc_flow_logs`, `waf`, `network_firewall`, `route53_resolver`, `global_accelerator`, `cloudfront` (standard logging v2) | These services. They all send with `delivery.logs.amazonaws.com`, so one of them opens the bucket for all | Yes |
| `cloudwatch_delivery` | Every other service that sends logs through CloudWatch Logs, such as VPC Lattice | Yes |

- **Give the service `module.<bucket>.ready.name` or `ready.arn`**, not `name` or `arn`. `ready` waits for the policy. Services check
  it when you turn the logs on.
- **Turning on a VPC flow log can change the policy of the bucket.** AWS writes that it "overwrites any existing policy" when your role may write it, and on another page that it only adds what is missing. We have not
  tried it. Plan the bucket again afterwards. If the plan shows a change of the policy, apply it.
- Canaries, Firehose and Athena write with an IAM role and need nothing here.
- Do not send the access logs of a log bucket to itself: each log makes a new one.

### Access points

An access point is one more name for the bucket, with its own rules. Use it when several teams share a bucket, or when a team may
come only from one VPC.

```hcl
access_points = {
  reports = {
    vpc   = { id = module.vpc.id }
    allow = { analysts = { principal_arns = [module.analysts.arn], prefix = "reports/", access = "read" } }
  }
}
```

| `access` | Allows |
| --- | --- |
| `read` (default) | Read and list files |
| `write` | Upload and delete files |
| `read_write` | Both |

- Apps use the ARN in `access_point_arns` in place of the bucket name.
- The rules limit only what goes through the access point. A role that has access to the bucket itself keeps it.
- Without `vpc`, it can be reached from the internet, but only by who is allowed. Public access is always off.
- In an IAM policy, files are `<access point ARN>/object/*`. For the VPC, its S3 endpoint must allow the access point **and** the
  bucket.
- `policy_statements` in an access point works as above; `/*` means the files behind it.
- `access_point_accounts` lets another account create an access point for your bucket, with `aws_s3_access_point` and
  `bucket_account_id`. That account decides who uses it.

### Access Grants

With S3 Access Grants you give a folder to a role, or to a **person or group of your company directory**, without a long bucket policy. The app asks AWS for access and gets keys for a short time that open only that folder.

| You need | Use |
| --- | --- |
| One or a few apps of yours | A policy in `security/iam/role`. It is simpler |
| Several teams or accounts, each with own rules | [`access_points`](#access-points) |
| People and groups of the company directory, or very many roles | `access_grants` |

1. Turn it on once per account and Region: `access_grants = { create = true }` in [`account-settings/s3`](../../../account-settings/s3/README.md#s3-access-grants).
2. Pass its `access_grants_instance_arn` as `instance_arn` here, and list the `grants`.
3. Give each role that asks the policy `access_grants_user_policy_json` of `account-settings/s3`.

- **The app must support it**: it calls `s3:GetDataAccess` first. A plain `s3:GetObject` with the own role does not use a grant.
- **AWS does not check names.** A wrong `directory_user` or `directory_group` is saved without an error and gives nobody access. Capital letters count.
- A grant allows, it never refuses. A role with rights in its own policy still gets in.
- `path` is only the start of the name: `reports` also opens `reports-old/`. End a folder with `/`.
- Each bucket has one location, `s3://<bucket>/`. A location that somebody made by hand for the same bucket stops the apply.
- Other accounts also need `account_ids` in `account-settings/s3`.

### Copies (replication)

`replication` copies new files to another bucket. Call the module once for each bucket.

| Case | On the source, in `replication` | On the target |
| --- | --- | --- |
| Same account, any Region | `bucket_arn`, `kms_key_arn` | Nothing |
| Another account | Also `account_id` | `replication_sources`, and the source account in the key policy |
| Two-way | `two_way = true` | The same, back to the first bucket |

```hcl
replication = {
  ireland = { bucket_arn = module.copy.ready.arn, kms_key_arn = module.kms_ireland.arn }
}
```

| Field | Default | Meaning |
| --- | --- | --- |
| `bucket_arn` | Required | `ready.arn` of the target. It waits until the target can take copies |
| `kms_key_arn` | Required with `customer_key` | Key in the Region of the target |
| `account_id` | `null` | Only for another account, which then owns the copies |
| `prefix`, `tags` | All files | Which files are copied. A file must have its tags when it is uploaded |
| `storage_class` | As the file | Such as `GLACIER_IR` for a cheap copy |
| `delete_markers` | `false` | A deleted file is also hidden in the target. Not together with `tags` |
| `metrics` | `false` | Paid. Needed for the alarm and the alert |
| `time_control` | `false` | Paid. AWS promises 99.9% of the files in 15 minutes. Turns on `metrics` |
| `two_way` | `false` | Also copies changes of tags and locks that were made on a copy |
| `priority` | By label | Only matters when two rules have the same target. The highest number wins |
| `enabled` | `true` | `false` stops the rule |

- **Two buckets can copy to each other in one apply**, also across accounts, only with the outputs of the module. Nothing waits in
  a circle: `ready` does not wait for replication, and `replication_role_arn` is built from the name.
- `replication_sources = { shop = { role_arn = module.source.replication_role_arn } }` lets the role in before it exists: the policy
  names the account and has a condition on `aws:PrincipalArn`. The key policy of the target can do the same, as in the
  [complete example](examples/main.tf).
- **Files that were there before are not copied.** Start S3 Batch Replication by hand for them.
- Files keep their kind of encryption. With `aws_key`, files that a client encrypted with a KMS key are not copied.
- With `object_lock`, the target needs it too. A version that you delete by its ID stays in the target.
- `replication_role` adds policies and a boundary to the role, or takes your own with `role = { arn }`. It needs the rights in
  [this AWS page](https://docs.aws.amazon.com/AmazonS3/latest/userguide/setting-repl-config-perm-overview.html).

### Object Lock

A locked version cannot be changed or deleted before its time is over. Three traps when "nobody may delete it" is the need:

- **A delete without a version hides the file.** S3 then puts a delete marker on top: the file is still there, but nobody sees it. `writer_policy_json` allows such a delete. Refuse it for everybody with a Deny on
  `s3:DeleteObject` in `policy_statements`.
- **A key that is deleted makes locked files unreadable.** For files that must last for years use `encryption = "aws_key"`, or a key that nobody may delete.
- **`COMPLIANCE` cannot be taken back**, also not for a wrong file or a test. Try it with `GOVERNANCE` and few days first.

| `object_lock` | Result |
| --- | --- |
| `{}` | On, without a time. The app sets it for each file |
| `{ mode = "GOVERNANCE", days = 30 }` | Every new file. A role with `s3:BypassGovernanceRetention` can still delete |
| `{ mode = "GOVERNANCE", event_hold = { years = 7 } }` | Every new file, until your app says that something has happened, such as the end of a contract, and then for 7 more years |
| `{ mode = "COMPLIANCE", years = 7 }` | Every new file. **Nobody can delete it, not even the root user or AWS Support** |

With `event_hold` a file stays locked **for ever** until a role with `s3:PutObjectRetention` releases it with `aws s3api put-object-retention`. `days` or `years` next to it are the shortest time in any case, and must not
be shorter than those of `event_hold`. `retention` and `lifecycle_rules` cannot remove the locked version before.

**It cannot be turned off again**, and versioning can then not be paused. Try `GOVERNANCE` with one day first.

### Notifications

| You want | Use |
| --- | --- |
| Many targets, FIFO queues, or filters on more than the name | `notifications = { eventbridge = true }` and a rule in `integration/eventbridge/rules`. [Paid](https://aws.amazon.com/eventbridge/pricing/) for each event, also for deletions by `retention` |
| One queue, topic or function, directly | `queues`, `topics`, `functions`: `arn`, `events`, `prefix`, `suffix` |

- `events` is `["s3:ObjectCreated:*"]` by default.
- S3 refuses two targets for the same event when their `prefix` and `suffix` overlap.
- For functions the module gives S3 the right to call them. The policy of a queue or topic must allow `s3.amazonaws.com`, and its
  key too: use `producers` of `integration/sqs` and `publishers` of `integration/sns` with the ARN of the bucket.
- **The policy must be there first.** Take `ready_arn` of `integration/sqs` and `integration/sns` for the queue or topic: it waits for the
  policy.
- This module owns all notifications of the bucket. What you add by hand is removed.

### Access logs

A line for each request to the bucket, off by default. Both can be on.

| Destination | Set | Cost |
| --- | --- | --- |
| Log group `/aws/vendedlogs/s3/<application>-<environment>-<name>/access-logs`, 3 days, encrypted as the bucket | `create = true` | For each GB |
| Text files in a log bucket of the same account and Region | `bucket = { name = module.logs.ready.name }` | Only the storage |

AWS delivers the logs within a few hours, and does not promise every line. Use a CloudTrail trail with data events for an audit.

### Alarms and alerts

Both are off by default. Alarms watch a number, alerts report a single file.

| Alarm key | Fires when | Default | Paid |
| --- | --- | --- | --- |
| `server_errors` | More than this percent of the requests get a 5xx error, for 15 minutes | 5 | Request metrics |
| `client_errors` | The same with 4xx errors | 25 | Request metrics |
| `first_byte_latency` | The slowest 1% wait longer than this, in milliseconds | Only with a threshold | Request metrics |
| `bucket_size` | The bucket is larger than this, in GiB, with old versions. Once a day | Only with a threshold | No metric, but it counts as 9 alarms |
| `<label>_replication_failed` | This many files were not copied in 5 minutes | 1 | `metrics` of the replication |

- Request metrics are created only while one of the first three alarms is on.
- With few requests a single error is already a high percentage. Raise the threshold or use `disabled`.
- `bucket_size` does not count the two tiers of `archive_tiers`.

| Alert event | Sent when | Needs |
| --- | --- | --- |
| `replication_failed` (default) | A file could not be copied | A replication with `metrics` or `time_control` |
| `replication_late` | A file was not copied in 15 minutes | A replication with `time_control` |

- S3 sends these two events only to SNS, SQS and Lambda, not to EventBridge. So an alert is a notification of the bucket, and there
  is no EventBridge rule.
- The topic needs `publishers = { alarms = "arn:aws:cloudwatch:<region>:<account>:alarm:*", bucket = module.<bucket>.arn }`, and its
  key must allow `cloudwatch.amazonaws.com` and `s3.amazonaws.com`. The complete example has both.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `policy_statements`, `access_points`, `access_point_accounts` or `access_grants`. For logs `log_source_accounts`, for copies `replication_sources` |
| Create it in another Region | One call for each Region, with its provider and a key of that Region. The name has the Region, so the same inputs work |
| Copy it to other Regions | `replication`, to a second call of this module |

### Files from Terraform

`files` uploads small files together with the bucket: rules, settings, templates, or the skills of an agent.

```hcl
files = merge(
  { "settings/prices.json" = { content = jsonencode({ currency = "EUR" }) } },
  { for path in fileset(path.module, "skills/*/SKILL.md") : path => { source = "${path.module}/${path}" } },
)
```

- A changed file is uploaded again at the next apply. With versions, the old one stays as an old version.
- **Taking an entry away deletes the file with all its old versions.**
- When somebody else deletes the file, the next apply brings it back. A `lifecycle_rules` entry with `delete_after_days` must not match it.
- `content_base64 = base64gzip(file("big.json"))` with `content_encoding = "gzip"` uploads a packed file that browsers unpack. `content_disposition = "attachment; filename=prices.json"` makes them save it.
- **`content` and `content_base64` are in the Terraform state**, so they must not hold a secret. Of `source` only the path and a checksum are there.
- `source_hash` is needed when Terraform makes the file in the same apply, such as `output_md5` of `archive_file`.
- The role that runs Terraform needs `s3:PutObject`, `s3:GetObject`, `s3:GetObjectTagging`, `s3:DeleteObject`, `s3:ListBucketVersions` and `s3:DeleteObjectVersion`, and on your key `kms:GenerateDataKey` and `kms:Decrypt`.
- The code of an app, and big or many files, belong into a pipeline with `aws s3 sync`: each file is one more resource in every plan.

### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it |
| --- | --- |
| Access Grants for an attribute of the login, such as `department=Finance`, or for one app of IAM Identity Center | `aws s3control create-access-grant`. Or use `directory_group` |
| [Default storage class](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-default-storage-class.html) of a bucket | Console. Or `lifecycle_rules` with `move_after_days = { INTELLIGENT_TIERING = 0 }` |
| Exclusions in a replication rule | Console. Or several rules with `prefix` |
| The matching key of a multi-Region KMS key in a replication rule | Console. Or name the key with `kms_key_arn` |
| Copies of files that were there before | [S3 Batch Replication](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-batch-replication-batch.html) |

### Not covered

| Left out | Why |
| --- | --- |
| Website hosting of S3 | It has no HTTPS. Use `network/cloudfront` or `hosting/amplify` |
| Encryption, storage class, tags and Object Lock of single `files`: `server_side_encryption`, `kms_key_id`, `bucket_key_enabled`, `object_lock_mode`, `object_lock_retain_until_date`, `object_lock_legal_hold_status`, `object_lock_event_hold`, `object_lock_event_hold_duration_days`, `object_lock_event_hold_duration_years` | The bucket decides, and `files` does not go with `object_lock`. For data of an app use `aws s3 sync` |
| `etag` of `files` | `source_hash` finds changes too, also with a KMS key, where `etag` does not work |
| `checksum_algorithm` of `files` | S3 adds a checksum to each upload by itself |
| `website_redirect` of `files` | Only for website hosting of S3 |
| ACLs, also `acl` of `files` and `target_grant` of the access logs | AWS recommends to keep them off. Policies do the same |
| Requester pays | For selling data. It breaks log delivery and anonymous reading |
| Storage class analysis | `INTELLIGENT_TIERING` or Storage Lens in `account-settings/s3` does more |
| Metadata tables | They live in a bucket that AWS manages, and stay when you remove them |
| Directory buckets (S3 Express One Zone) | Other rules for almost everything. Use [`storage/s3/express`](../express/README.md) |
| Object Lambda | Closed to new customers |
| MFA delete (`mfa`, `mfa_delete`) | Only the root user can set it, and lifecycle rules then do not work |
| `date` in a lifecycle rule | S3 keeps applying it after that day, also to newer files. Days count from each upload |
| `transition_default_minimum_object_size` | `larger_than_bytes` sets the smallest size for each rule |
| `simple_prefix` of the access logs | The log files are sorted by account, bucket and day, so that Athena reads less |
| `filter` of the request metrics | The alarms watch the whole bucket |
| `existing_object_replication` | S3 refuses it. Use S3 Batch Replication |
| `token` of Object Lock and replication | A code from AWS Support for buckets that did not have Object Lock |
| `object_lock_enabled` | `object_lock` turns it on with a resource of its own, also for a bucket that exists |
| `bucket_prefix` | It gives a random name. Names are fixed here |
| `skip_destroy` of the public access block | It would leave the block in AWS when Terraform removes it |

## Security & Compliance Guardrails

- **Private by default.** Public access is blocked, ACLs are off, and only `public_read` opens the bucket, for reading.
- **HTTPS only, with TLS 1.2 or newer.** `min_tls_version = "1.3"` refuses older clients.
- **Nothing is lost by accident.** A bucket with files cannot be destroyed while `force_destroy = false`, and a deleted file can be
  brought back for 30 days.
- The replication role reads only this bucket, writes only to its targets, and uses the keys only through S3.
- The role trusts `s3.amazonaws.com` without a condition, as in the AWS docs.
- `s3:*` is in three places. Two are the TLS rules, which only deny. The third lets the access points of this call in. What they may do
  is in their own policies, as AWS recommends.
- `log_delivery` opens the bucket only for services that work for your account or `log_source_accounts`.

The scanner `trivy` reports four rules that are a choice of the caller here, so the code skips them:

| Rule | On | Reason |
| --- | --- | --- |
| `AWS-0087`, `AWS-0093` | `aws_s3_bucket_public_access_block.this` | Both settings go off only with `public_read` |
| `AWS-0089` | `aws_s3_bucket.this` | Access logs cost money, so they are off by default: `access_logs` |
| `AWS-0090` | `aws_s3_bucket_versioning.this` | Versions are on by default. Log buckets do not need them |

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption at rest | `encryption`: your key by default, or `aws_key`. S3 always encrypts, so there is no `off`. |
| Encryption in transit | Always. HTTPS only, TLS 1.2 or newer. |
| IAM | One role, only with `replication`. `managed_policy_arns`, `permissions_boundary_arn`, or your own role. |
| Public access | Off. `public_read` turns it on, for reading only. |
| Secrets | None. |
| Logs | Off. `access_logs`: a log group with 3 days and the key of the bucket, or a log bucket. |
| Alarms and alerts | Off. See [Alarms and alerts](#alarms-and-alerts). |
| Backup | Versions are on, old ones stay 30 days. `backup` adds the bucket to your AWS Backup plan, and then you can go back to any second (point-in-time recovery). Off by default, because it needs a plan of yours. [How to restore](../../backup/README.md#restore) |
| Deletion protection | AWS has no setting. S3 refuses to delete a bucket with files, and `force_destroy` is `false`. `object_lock` protects files. |
| High availability | Regional: AWS keeps files in at least three zones. A copy in another Region is a choice: `replication`. |
| Cost | Bucket key and clean-up are on. Everything that costs extra is off. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24
nothing in this module was on the AWS maintenance, sunset or shutdown lists.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A shop with every input of the module. All buckets are created in one apply:

- `uploads`: the bucket of the app, with everything that can be combined.
- `uploads_ireland`: a two-way copy in another Region. `vault`: a one-way copy of invoices in the account `444455556666`.
- `logs`: a bucket for logs of AWS services. `waf_logs`: one with the fixed name that WAF wants.
- `contracts`: files that stay locked until the app releases them.
- `downloads`: public files, two of them from Terraform.

**Before you apply it:** the VPC, the queue, the topic `deleted-files`, the function, the backup plan with its role, the two IAM policies,
the role in the other account and the organization are placeholders. Object Lock stays on forever, and it keeps each file for 7 days.
Request metrics, `time_control`, `metrics`, the log group, events to EventBridge and `transfer_acceleration` cost money.

These cannot be combined in one bucket:

| Shown | Not together with |
| --- | --- |
| `encryption = "customer_key"` | `public_read`, `log_delivery` with `alb` or `s3_access_logs` |
| `object_lock` | `versioning = false`, `log_delivery` with `s3_access_logs` |
| `replication`, `replication_sources`, `backup` | `versioning = false` |
| `replication_role.managed_policy_arns` | `replication_role.role` |

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-`. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Lowercase letters, digits and `-`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `bucket_name` | Replaces `<application>-<environment>-<name>`. See [Name](#name-of-the-bucket). | `string` | `null` | No |
| `bucket_namespace` | `account-regional` or `global`. | `string` | `"account-regional"` | No |
| `force_destroy` | Delete all files, also files locked with GOVERNANCE, together with the bucket. Apply it before the destroy. | `bool` | `false` | No |
| `encryption` | `customer_key` or `aws_key`. See [Encryption](#encryption). | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your key, in the account and Region of the bucket. Required with `customer_key`. | `string` | `null` | No |
| `min_tls_version` | `1.2` or `1.3`. | `string` | `"1.2"` | No |
| `versioning` | Keep old versions of files. `false` pauses it. | `bool` | `true` | No |
| `retention` | `{ delete_after_days, delete_old_versions_after_days = 30, keep_old_versions, abort_uploads_after_days = 7 }`. See [Clean-up](#clean-up). | `object({...})` | `{}` | No |
| `lifecycle_rules` | Label to `{ enabled = true, prefix, tags, larger_than_bytes, smaller_than_bytes, move_after_days = {}, move_old_versions_after_days = {}, delete_after_days, delete_old_versions_after_days, keep_old_versions }`. | `map(object({...}))` | `{}` | No |
| `archive_tiers` | Label to `{ enabled = true, prefix, tags, archive_after_days, deep_archive_after_days }`. Only for `INTELLIGENT_TIERING`. | `map(object({...}))` | `{}` | No |
| `object_lock` | `{ mode, days, years, event_hold = { days, years } }`, or `{}`. **Cannot be turned off.** See [Object Lock](#object-lock). | `object({...})` | `null` | No |
| `public_read` | `{ paths = ["*"] }`. See [Public files](#public-files). | `object({...})` | `null` | No |
| `log_delivery` | AWS services that may write logs. See [Log buckets](#log-buckets). | `set(string)` | `[]` | No |
| `log_source_accounts` | Other accounts whose services may write logs. | `set(string)` | `[]` | No |
| `policy_statements` | Label to `{ effect = "Allow", actions, resource_suffixes = ["", "/*"], principals = [{ type, identifiers }], conditions = [{ test, variable, values }] }`. See [Who gets in](#who-gets-in). | `map(object({...}))` | `{}` | No |
| `access_points` | Label to `{ vpc = { id }, allow = { <label> = { principal_arns, access = "read", prefix = "" } }, policy_statements = {} }`. See [Access points](#access-points). | `map(object({...}))` | `{}` | No |
| `access_grants` | `{ instance_arn, grants = { <label> = { principal_arn, directory_user, directory_group, path = "", one_file = false, access = "read" } }, role = { arn }, managed_policy_arns = [], permissions_boundary_arn }`. See [Access Grants](#access-grants). | `object({...})` | `null` | No |
| `access_point_accounts` | Label to `{ account_id, access = "read", prefix = "" }`. | `map(object({...}))` | `{}` | No |
| `cors_rules` | Label to `{ origins, methods, headers = [], expose_headers = [], max_age_seconds = 3000 }`. Gives no access by itself. | `map(object({...}))` | `{}` | No |
| `replication` | Label to a copy. See the [fields](#copies-replication). | `map(object({...}))` | `{}` | No |
| `replication_role` | `{ role = { arn }, managed_policy_arns = [], permissions_boundary_arn }`. | `object({...})` | `{}` | No |
| `replication_sources` | On the target: label to `{ role_arn }` of the source in another account. | `map(object({...}))` | `{}` | No |
| `notifications` | `{ eventbridge = false, queues = {}, topics = {}, functions = {} }`, by label `{ arn, events, prefix, suffix }`. See [Notifications](#notifications). | `object({...})` | `{}` | No |
| `access_logs` | `{ create = false, retention_in_days = 3, bucket = { name, prefix = "s3-access-logs/" } }`. See [Access logs](#access-logs). | `object({...})` | `{}` | No |
| `inventories` | Lists of all files, in a bucket of the same Region. Label to `{ enabled = true, prefix, frequency = "Weekly", format = "Parquet", old_versions = true, fields, bucket = { arn, account_id, prefix, kms_key = { arn } } }`. | `map(object({...}))` | `{}` | No |
| `transfer_acceleration` | Faster uploads from far away, over another address. Paid for each GB. | `bool` | `false` | No |
| `abac` | Use tags of the bucket in IAM policies. Terraform then needs `s3:TagResource`, `s3:UntagResource` and `s3:ListTagsForResource`. | `bool` | `false` | No |
| `backup` | `{ plan_id, role_arn }` of an existing plan. Turns on EventBridge, because continuous backups stop without it. It is [paid](https://aws.amazon.com/eventbridge/pricing/) for each event. | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. See [Alarms and alerts](#alarms-and-alerts). | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["replication_failed"], enabled = true }`. | `map(object({...}))` | `{}` | No |
| `files` | Path in the bucket to `{ source, source_hash, content, content_base64, content_type, content_encoding, content_disposition, content_language, cache_control, metadata = {} }`. See [Files from Terraform](#files-from-terraform). | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the bucket. | No |
| `arn` | ARN of the bucket, for IAM policies, `producers` of `integration/sqs` and `publishers` of `integration/sns`. Does not wait for the policy. | No |
| `name` | Name with its end, for the settings of an app. The same as `id`. | No |
| `ready` | `{ name, arn }`, only when policy, versions, encryption and Object Lock are set. For services that send logs, and for `replication`, `inventories` and `access_logs` of other buckets. | No |
| `bucket_regional_domain_name` | DNS name, for the origin of `network/cloudfront`. | No |
| `reader_policy_json` | Policy for a role of this account that lists and reads every file, with the key. For `inline_policies` of `security/iam/role` and of the compute modules. | No |
| `writer_policy_json` | The same, and writes and deletes files. It cannot delete old versions. | No |
| `file_versions` | Path in `files` to the version ID of the file, for `code.s3.version` of `compute/lambda`. | No |
| `replication_role_arn` | Role that copies files, for `replication_sources` and the key policy of the target. Known before the role exists, and also without `replication`. | No |
| `access_point_arns` | Label of `access_points` to ARN. For the IAM policies of `security/iam/role`, and for apps in place of the bucket name. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, `bucket_name`, `bucket_namespace` | **The bucket keeps its name**, so that no change can delete your files. Only tags, roles and alarms get the new name. For a new name, make a second bucket and copy the files |
| `encryption`, `kms_key_arn` | For new files only. Old files need the old key |
| `versioning` to `false` | Old versions stay until `retention` deletes them. Fails with `object_lock` or a replication |
| Entry of `files` removed, or its path changed | **Deletes the file with all its old versions** |
| Removing `object_lock` | Object Lock stays on. Only the default time goes |
| Label or VPC of an access point | Replaces it. Its ARN stays the same for the same label |
| Removing `replication` | Stops new copies. Files in the target stay |
| Removing `notifications`, `alerts` and `backup` | Turns off EventBridge for this bucket |
| Destroy | Fails while files or old versions are in the bucket. Set `force_destroy = true` and **apply** first |

**Bring back a file:** delete its delete marker, or copy the old version over the new one:
`aws s3api copy-object --copy-source "<bucket>/<file>?versionId=<id>" --bucket <bucket> --key <file>`.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `AccessDenied` when the policy is written | A public statement, and the bucket, account or organization blocks public access | See [Public files](#public-files) |
| `AccessDenied` for a role with S3 rights | It has no right on the key, or it uses HTTP | Add `kms:Decrypt` or `kms:GenerateDataKey` |
| `Unable to validate the following destination configurations` | The policy of the queue or topic is not there yet | Use `ready_arn` of the queue or topic, or apply again |
| Files stay `FAILED` in a replication | A key or the policy of the target does not allow the role | Fix it, then S3 Batch Replication. Lifecycle rules do not touch such files |
| No ALB or S3 access logs | The log bucket uses a KMS key | `encryption = "aws_key"` |
| Flow logs or a trail cannot be created | The service checked the bucket before its policy was there | Use `ready.name` or `ready.arn` |
| A continuous backup stopped | EventBridge was turned off by hand | Apply again; `backup` turns it on |

AWS [quotas](https://docs.aws.amazon.com/general/latest/gr/s3.html): 10,000 buckets for each account (can be raised), 1,000 lifecycle
rules and 100 notifications for each bucket, 20 KB for the policy. The module checks the policy, not the quotas.

### Sandbox test

`tests/sandbox` creates a log bucket for every service, a target for copies, a bucket that goes from the defaults to almost every
feature, a bucket with `files`, where one file changes, and an empty bucket with `object_lock` and `event_hold`. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It works only in the normal `aws` partition, and not in Bahrain and UAE.
- Not covered: `public_read`, because the account may block it; files in a bucket with `object_lock`, because they stay; another account; queues, functions
  and `backup`.
- **Put no file into the bucket with `locked` in its name.** It is locked until somebody releases it, and the bucket then stays.
- It makes the instance of S3 Access Grants, so the Region must not have one yet. Pass `-var sandbox_principal_arn=<ARN of an IAM role>`.
- The KMS key stays in "Pending deletion" for 7 days.

## AWS References

- Names: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/gpbucketnamespaces.html>
- Public access: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html>
- Bucket keys: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-key.html>
- Lifecycle rules: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/intro-lifecycle-rules.html>
- Log senders: [ALB](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html),
  [NLB](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/enable-access-logs.html),
  [S3](https://docs.aws.amazon.com/AmazonS3/latest/userguide/enable-server-access-logging.html),
  [flow logs](https://docs.aws.amazon.com/vpc/latest/userguide/flow-logs-s3-permissions.html),
  [CloudTrail](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/create-s3-bucket-policy-for-cloudtrail.html),
  [Config](https://docs.aws.amazon.com/config/latest/developerguide/s3-bucket-policy.html),
  [WAF](https://docs.aws.amazon.com/waf/latest/developerguide/logging-s3.html),
  [CloudWatch Logs](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-infrastructure-V2-S3.html)
- Access logs in CloudWatch Logs: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/sal-cw-enabling.html>
- Access points: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-points-policies.html>
- Replication and keys: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-config-for-kms-objects.html>
- Replication events: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-metrics-events.html>
- Object Lock: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock-managing.html>
- Metrics: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/metrics-dimensions.html>
- AWS Backup for S3: <https://docs.aws.amazon.com/aws-backup/latest/devguide/s3-backups.html>
