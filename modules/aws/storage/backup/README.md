# AWS Backup Module

A vault, and plans that say what goes into it, when, and for how long. A plan with only a tag makes a backup **every day at 03:00 UTC and keeps it for 35 days**.

With only the required inputs you get an empty vault with your key, from which nobody can delete backups by hand.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One vault and its plans for each environment. For copies a second one, best in another account |
| Price while idle | Storage of the backups |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `plans[*].schedules[*].copy_to[*].vault_arn` | `storage/backup` `arn` | A copy in another Region or account |
| `plans[*].resources.arns` | `database/rds/aurora` `arn`, `database/rds/instance` `arn`, `database/dynamodb` `arn`, `storage/efs` `arn` | What is backed up. By `tags` is easier |
| `reports.bucket_name` | `storage/s3/standard` `name` | A list of all backups, for an audit. The bucket must let `reports_role_arn` in, see [Reports](#reports) |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the backups |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a failed backup |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `integration/sns` `publishers[*]`, `storage/backup` `plans[*].schedules[*].copy_to[*].vault_arn` |
| `plan_ids` | `analytics/redshift` `backup.plan_id`, `compute/ec2` `backup.plan_id`, `compute/eks` `backup.plan_id`, `database/dsql` `backup.plan_id`, `storage/s3/standard` `backup.plan_id` |
| `role_arn` | `analytics/redshift` `backup.role_arn`, `compute/ec2` `backup.role_arn`, `compute/eks` `backup.role_arn`, `database/dsql` `backup.role_arn`, `storage/s3/standard` `backup.role_arn` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `force_delete` | `true` | `false` | `false` | `false` |
| `stop_manual_deletion` | `false` | `true` | `true` | `true` |
| `alarms.create` | `false` | `true` | `true` | `true` |

`schedules[*].keep_days`: 3 in dev, 7 in uat, 14 in preprod, 35 or more in prod. `continuous` stays on in every environment. In prod add `copy_to`, `lock` and `restore_tests`: a backup that nobody has restored is only a hope. Other modules join a plan with `backup = { plan_id, role_arn }`.

## Architecture & Managed Resources

```mermaid
flowchart LR
  tagged[Resources with the tag] --> selection["aws_backup_selection.this[plan-tags]"]
  arns[Resources by ARN] --> selection2["aws_backup_selection.this[plan-arns]"]
  selection --> plan["aws_backup_plan.this[key]"]
  selection2 --> plan
  role["module.role"] --> plan
  plan --> vault["aws_backup_vault.this"]
  key[security/kms] -->|kms_key_arn| vault
  plan -->|copy_to| other[Vault in another Region or account]
  plan -->|air_gapped| air["aws_backup_logically_air_gapped_vault.this"]
  hold[legal_holds] -->|no deletion| vault
  vault --> tests["aws_backup_restore_testing_plan.this[key]"]
  vault --> alarms[module.alarms]
  alerts[alerts] --> event["aws_cloudwatch_event_rule.alert[label]"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_backup_vault.this` | On | Off with `existing_vault` |
| `aws_backup_vault_policy.this` | On | `stop_manual_deletion`, `accept_copies_from`, `force_delete` |
| `aws_backup_vault_lock_configuration.this` | Off | `lock` |
| `aws_backup_logically_air_gapped_vault.this` | Off | `air_gapped_vault` |
| `aws_cloudcontrolapi_resource.legal_hold["<label>"]` | One per entry | `legal_holds` |
| `aws_backup_plan.this["<plan>"]` | One per entry | `plans` |
| `aws_backup_selection.this["<plan>-tags"]`, `["<plan>-arns"]` | One for the tags and one for the ARNs | `plans[*].resources` |
| `module.role` ([`security/iam/role`](../../security/iam/role/README.md)) | With `plans` or `restore_tests` | Off with `role` |
| `aws_backup_restore_testing_plan.this`, `aws_backup_restore_testing_selection.this` | One per entry | `restore_tests` |
| `aws_backup_framework.this` | Off | `audit` |
| `aws_backup_report_plan.this["<about>"]` | Off | `reports` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |

**Before you start:** each service, such as RDS or S3, must be turned on for AWS Backup once for each Region. [`account-settings/backup`](../../account-settings/backup/README.md) does that. A
service that is off is skipped **without an error** when you select by tag. Aurora, Neptune and DocumentDB are skipped also when you give their ARN.

### Schedules

Each plan has one schedule named `daily` until you write your own. All fields are optional.

| Field | Default | Meaning |
| --- | --- | --- |
| `every` | `day` | `hour`, `day`, `week`, `month` or `year` |
| `at` | `03:00` | Time of day, in `timezone`. For `hour` only the minutes count |
| `on_weekday`, `on_day`, `in_month` | `SUN`, `1`, `1` | For `week`; for `month` and `year` (1 to 28); for `year` |
| `cron` | - | Your own `cron(...)`, in place of the fields above |
| `keep_days` | `35` | Then AWS deletes the backup |
| `cold_after_days` | - | Move to cheaper storage. `keep_days` must be at least 90 more. Only some services can do this |
| `continuous` | On with `include_s3`, for one schedule of each plan. Else off | Go back to any second (S3, RDS, Aurora, SAP HANA). At most 35 days. See [Point-in-time recovery](#point-in-time-recovery) |
| `copy_to` | `{}` | Label to `{ vault_arn, keep_days, cold_after_days }`. `keep_days` is that of the schedule if you leave it out |
| `air_gapped` | `false` | A second backup in the vault of `air_gapped_vault`, as long as `keep_days`. AWS copies nothing there that is encrypted with a key of AWS, such as `aws/ebs` or `aws/rds`, and no `continuous` backup of Aurora: give Aurora a schedule without it |
| `start_within_minutes`, `finish_within_minutes` | `480`, `10080` | The job fails when it is later |
| `tags` | `{}` | Extra tags of the backups, at most 6. AWS allows 10 tags for a backup, so `tags` of the module are not on it |

- **Two schedules of a plan must not overlap.** Between `at` and `at` + `start_within_minutes` AWS makes only the backup of the schedule with the longer `keep_days`, with only the copies of that schedule. Give them
  other times. Next to an hourly schedule set `start_within_minutes = 60`, or there is no hourly backup for 8 hours.

### Point-in-time recovery

| Resource | Where it comes from |
| --- | --- |
| Bucket | **Only from here.** With `include_s3` it is on by itself |
| RDS, Aurora | On in `database/rds/instance` and `database/rds/aurora`. `continuous` here is not needed |
| SAP HANA on EC2 | Only from here, with `continuous = true` |
| DynamoDB, Keyspaces, DocumentDB, Neptune | On in their own modules. AWS Backup makes only snapshots of them, and none of Keyspaces |
| All others, such as EFS, EBS and Redshift | AWS has none. They get normal backups, also from a schedule with `continuous` |

- **With `include_s3`, one schedule of each plan is continuous:** the one with the longest `keep_days` that is not above 35 and has no `cold_after_days` and no `air_gapped`. A resource can have only one continuous
  backup. If you set `continuous = true` in a schedule, only yours is. `continuous = false` turns it off for a schedule. A plan with only long schedules has none: add a daily one.
- **The bucket must send its events to EventBridge, or the backup silently misses all new files.** `backup` of `storage/s3/standard` turns that on. A bucket that you choose by tag or ARN needs
  `notifications = { eventbridge = true }`.
- **RDS and Aurora in a plan with `continuous`:** AWS Backup then owns their automatic backups. Set `backup_retention_days` of the database to the same number as `keep_days`, and leave out `backup_window`. Otherwise each
  apply of the database tries to change them back, and AWS refuses that. Easier: put buckets and databases into different plans.
- A copy from `copy_to` goes back only to the time of the copy, not to any second.

### What is backed up

- `tags`: a resource must have **all** of them. A new resource with the tags is in from the next backup.
- `tags_like`: the same with `*` in the value, such as `{ Backup = "daily*" }`. Upper and lower case count.
- `arns`: these resources, or a pattern such as `arn:aws:dynamodb:*:*:table/shop-*`.
- With both, everything from `tags` and everything from `arns` is backed up. `except` leaves out some ARNs. `except_tags`, and `except_tags_like` with `*`, leave out resources with this value of a tag. **AWS describes this only for [resources that have tags](https://docs.aws.amazon.com/aws-backup/latest/devguide/API_Conditions.html): one without any tag may get no backup.** Tag everything, or name such a resource in `arns` of a plan without `except_tags`.
- For "one tag or the other" write two plans.

Modules such as `database/dsql` and `storage/s3/standard` can also add themselves: `backup = { plan_id = module.backup.plan_ids["daily"], role_arn = module.backup.role_arn }`.
**Buckets need `include_s3 = true` here**, also those that a tag selects, that join this way or that an EKS cluster uses. Without it each of their backups fails.
Do not select the same resource in both ways, or you pay for two backups.

### Protection against deletion

| Step | What it stops | Can it be undone? |
| --- | --- | --- |
| `stop_manual_deletion` (on) | People and roles that delete a backup by hand | Yes, by who may change the policy of the vault |
| `lock` with `governance` | Also administrators, until somebody with `backup:DeleteBackupVaultLockConfiguration` removes the lock | Yes |
| `lock` with `compliance` | Everybody, also the root user and AWS | **Never, after `grace_days`. You pay for the backups until their end.** Needs `cannot_be_undone = true` |
| `legal_holds` | Everybody, and also the normal end of the backup, for the backups that exist when you make the hold | Yes, by taking the entry away, or by who has `backup:CancelLegalHold` |
| `air_gapped_vault` | Also the loss of the whole account: the vault is always locked and can be shared with `security/ram` | No, while it has backups |

### Legal holds

A [legal hold](https://docs.aws.amazon.com/aws-backup/latest/devguide/legalhold.html) keeps backups that a court, an authority or your lawyers ask for. Set it only when somebody asks, and give the reason in `description`.

| | `lock` | `legal_holds` |
| --- | --- | --- |
| Protects | Every backup of the vault, also later ones | The backups that exist when you make the hold, of vaults or of single resources |
| Until when | The `keep_days` of each backup | No end: until the hold is released. The backup stays also after its `keep_days` |
| Who can end it | `governance`: who has the right. `compliance`: nobody | Who has `backup:CancelLegalHold` |

Both work together. A backup can have several holds, and stays until the last one is gone.

- **A hold does not grow.** Backups made later are not in it. For them add an entry with another label.
- **Continuous backups are never held**, so also not the point-in-time recovery of buckets. Copies in another Region or account have no hold either: make one there.
- **Taking an entry away releases the hold**, and so does `terraform destroy`. The backups that are past their end are [deleted within 24 hours](https://docs.aws.amazon.com/aws-backup/latest/devguide/legalhold.html). The others follow their `keep_days` again. AWS keeps only the record of the hold, for 180 days if nothing else is asked for.
- **A change of `description`, `title` or the choice of backups makes a new hold first and then releases the old one**, so there is no gap. The new one takes only backups that still exist. Do not rename a label: the order is then not fixed. Add the new label, apply, and then remove the old one.
- The release needs a reason. The type has no field for it, so AWS writes its own text. For a reason of yours release the hold with `aws backup cancel-legal-hold --legal-hold-id <id> --cancel-description "<why>"`. The next plan then stops with a message until you take the entry away.
- To make sure that nobody releases a hold by mistake, deny `backup:CancelLegalHold` to the role that runs Terraform. Then such an apply fails.
- Look at what is held: `aws backup list-recovery-points-by-legal-hold --legal-hold-id <id>`. An empty list is no error. Do this after each new hold.
- A held backup costs storage until the release. AWS allows 50 active holds for each account.
- While a hold exists, `force_delete` and a new key cannot delete the vault with its backups. Release the hold first. A hold also does not stop [`ec2:DisableImage`](https://docs.aws.amazon.com/aws-backup/latest/devguide/vault-lock.html), which blocks the restore of a server.

The provider has no resource for it, so the module makes it through Cloud Control (`AWS::Backup::LegalHold`). Who applies needs `backup:CreateLegalHold`, `backup:GetLegalHold`, `backup:CancelLegalHold`, `backup:TagResource`, `backup:UntagResource` and `backup:ListTags`, and for Cloud Control `cloudformation:CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`, `GetResourceRequestStatus` and `DescribeType`.

Not confirmed without AWS: that AWS takes ARNs in `resource_arns` (its documentation says only "resources"), that a hold without any backup works, and which reason AWS writes at the release.

### Reports

`reports` puts a list of all backups into a bucket each day. AWS writes it with a role of its own, which it makes with the first report plan. The bucket must let this role in, or **no report arrives and nothing says so**:

```hcl
encryption = "aws_key"

policy_statements = {
  BackupReports = {
    actions           = ["s3:PutObject"]
    resource_suffixes = ["/*"]
    principals        = [{ type = "AWS", identifiers = [module.backup.reports_role_arn] }]
    conditions        = [{ test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] }]
  }
}
```

The output waits for the report plan, so the first apply works. With a key of yours the role also needs `kms:GenerateDataKey` in the key policy, which you can add only after the role exists.

**The whole organization in one report:** in the management account, or one with [delegated rights](https://docs.aws.amazon.com/aws-backup/latest/devguide/manage-cross-account.html), set `accounts = ["ROOT"]`, or single `accounts` or
`organization_units`. `regions = ["*"]` takes all Regions, then only as `CSV`. The report about `compliance` is always about one account.

### A key of yours for the air-gapped vault

By default a key that AWS owns encrypts it, and AWS recommends that. If your rules want a key of yours, set `air_gapped_vault.kms_key`. **Take a key of another account**, best in an organization only for recovery: whoever
destroys the key destroys the backups, and a key in the same account falls with it. The key can never be changed: another one makes a new vault, and taking `kms_key` away changes nothing. [Key policy of AWS](https://docs.aws.amazon.com/aws-backup/latest/devguide/logicallyairgappedvault.html).

### Restore tests

A backup that nobody has restored may not work. `restore_tests` restores the newest one, waits `keep_hours`, and deletes the copy.
**You pay a [fixed price](https://aws.amazon.com/backup/pricing/) for each resource in each test**, the restored GB, and the copy while it runs. By default a test takes every resource of its type: name a few in `arns`, or choose them with `tags` and `except_tags`. To change a test from `arns` to `tags`, also give it a new name: Terraform keeps the old ARNs otherwise.
A restored database or server needs a network: give it in `settings`, such as `{ dbSubnetGroupName = "..." }`. The names are in the
[AWS list](https://docs.aws.amazon.com/aws-backup/latest/devguide/restore-testing-inferred-metadata.html).

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `accept_copies_from` in the vault that gets the copies. Its key must allow the other account, and `cross_account_backup` of `account-settings/backup` must be on |
| Create it in another Region | `providers = { aws = aws.<alias> }`. A plan backs up only its own Region |
| Copy it to other Regions | Call the module there without `plans`, and use its `arn` in `copy_to[*].vault_arn` |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Search in backups (index of EBS and S3 backups) | Console or CLI | |
| Approval by several people for an air-gapped vault | Console or CLI | Turn it on first with `multi_party_approval` of `account-settings/backup` |

### Not covered

| Left out | Reason |
| --- | --- |
| `aws_backup_vault_notifications` | It knows only one topic for each vault. `alerts` can send to many topics |
| `target_logically_air_gapped_backup_vault_arn` of a schedule | `air_gapped` makes a copy instead. With the argument, AWS keeps some backups only in the air-gapped vault, where `restore_tests` do not look |
| `selection_tag` | It takes a resource with any one of the tags. Two plans do the same and are easier to read |
| `exclude_vaults` of a restore test | The tests look only into the vault of this module |
| `role_arn`, `schema` and `type_version_id` of a legal hold | It is made with the rights of the person who applies, and the provider reads the current version of the type |
| `compliance_resource_ids` of a check | A check of one single resource. Give it a tag, and use `audit.only_tags` |

## Security & Compliance Guardrails

- The role trusts only AWS Backup, and gets the restore policy only with `restore_tests` and the S3 policies only with `include_s3`.
- The policies of AWS for this role reach all resources of the account. AWS has no smaller ones; `permissions_boundary_arn` can limit them.
- With `air_gapped_vault.kms_key` the role may also use this key, only through AWS Backup.
- A schedule that does not fit `lock` fails at plan. In AWS each backup would fail.

### Key policy

The key must let the role use it. A key of `security/kms` does: it leaves the decision to IAM. For copies from another account, that account needs `kms:Decrypt`, `kms:DescribeKey`, `kms:GenerateDataKey`, `kms:ReEncrypt*` and
`kms:CreateGrant` on the key of the vault that gets them.

The key in `air_gapped_vault.kms_key` must allow the backup role `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey` and `kms:CreateGrant`, and the role that runs Terraform `kms:DescribeKey` and `kms:CreateGrant`.

Some services, such as EBS and RDS, keep the key of the resource for the backup. For a copy to another account this must be a key of yours, **and its key policy must allow the account that gets the copy**: `kms:DescribeKey`, `kms:Encrypt`,
`kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, and `kms:CreateGrant` with `kms:GrantIsForAWSResource`.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | `stop_manual_deletion` is on and `force_delete` is `false`: AWS refuses to delete a vault with backups. `lock` and `legal_holds` are off. |
| Backup | This is the backup. Point-in-time recovery of buckets is on with `include_s3`. `copy_to` keeps a second one elsewhere. |
| Encryption | Your key by default. `encryption = "aws_key"` uses `aws/backup`. Copies to other accounts then work only for services that AWS Backup [manages fully](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html#features-by-resource), such as S3, EFS and DSQL, not for RDS, Aurora, EBS and EC2. |
| Encryption in transit | AWS Backup uses only TLS. |
| Logging | Not offered by AWS Backup. Calls are in CloudTrail; `reports` write a list to a bucket. |
| Alarms | Off. See [Alarms and alerts](#alarms-and-alerts). |
| IAM | One role for backups, or yours. |
| Public access | None. |
| High availability | A vault is Regional. Use `copy_to` for the loss of a Region. |
| Secrets | None. |
| Cost | Storage by GB, and traffic of copies. Restore tests, `audit` and `malware_scan` are off. Backups with a legal hold cost storage until the release. |

### Alarms and alerts

| Alarm | What to do |
| --- | --- |
| `failed_backups` | Read the message of the job: mostly a right of the role or of the key |
| `late_backups` | Raise `start_within_minutes`, or choose another time |
| `failed_deletions` | Old backups stay and cost money. Delete them by hand |
| `incomplete_backups` | Repair the source and make a backup by hand |
| `failed_copies_<plan>_<schedule>_<label>` | Look at the policy, the key and the lock of the other vault |
| `failed_restore_<name>` | Your backup may not work. Look at the restore job |

`failed_restore_<name>` counts all restores of that service in the Region.

| Event of `alerts` | You get a message when |
| --- | --- |
| `backup_failed` (default) | A backup fails, is stopped or does not start in time |
| `copy_failed` (default) | A copy from this vault fails |
| `vault_changed` | Somebody changes or deletes the vault |

### Restore

1. Find the backup in the vault, and note its ARN.
2. Restore it in the console or with `aws backup start-restore-job`. AWS makes a **new** resource. The role needs `restore_tests` or the policy `AWSBackupServiceRolePolicyForRestores` in `managed_policy_arns`.
3. Check the data, then point the application to the new resource, and import it into Terraform.

**A bucket at a point in time.** The target is a bucket with versions, best a new and empty one. `RestoreTime` is needed for a continuous backup:

```bash
aws backup start-restore-job --resource-type S3 --iam-role-arn <role> --recovery-point-arn <ARN of the backup> \
  --metadata '{"DestinationBucketName":"shop-prod-uploads-restored","EncryptionType":"original","RestoreTime":"2026-12-24T10:00:00Z"}'
```

The role also needs `AWSBackupServiceRolePolicyForS3Restore`. The last 15 minutes may be missing.

**RDS and Aurora at a point in time:** use `restore` of [`database/rds/instance`](../../database/rds/instance/README.md#restore) or [`database/rds/aurora`](../../database/rds/aurora/README.md#restore), also when AWS Backup owns the backups.

### Sandbox test

`tests/sandbox` has two files. How to run them: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

| File | What it does |
| --- | --- |
| `integration.tftest.hcl` | A key, a bucket for reports, and a vault with a plan that chooses by tags and ARNs, restore tests, an air-gapped vault with your key, reports about several Regions and alarms. Then only the vault, with its policy and a lock, and legal holds: for the vault, for a table, and a changed one |
| `audit.tftest.hcl` | The checks of `audit` for one tag, then for some types |

- **`audit.tftest.hcl` needs AWS Config, which must record in the Region.** Otherwise leave it out with `-filter=tests/sandbox/integration.tftest.hcl`.
- No resource fits the plan, so there is no backup. AWS Config and the checks cost a little. A run over 03:00 or 05:00 UTC changes nothing.
- The Region must have air-gapped vaults, and `us-east-1` and `eu-west-1` must be on in the account.
- Not covered: `reports.accounts` and `organization_units`, which need the management account of an organization; a key of another account for the air-gapped vault; a lock with
  `compliance`, which can never be removed; `malware_scan`; a real backup, copy or restore; and a report that arrives, because the bucket has no policy for it.
- The legal holds hold nothing, because there is no backup. If AWS refuses an empty hold, leave these two runs out. The records of released holds stay for some time.
- The KMS key stays in "Pending deletion" for 7 days. The roles that AWS makes for AWS Backup and its reports stay in the account.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

1. `backup`: databases every day with a copy in another Region, a second backup each day for the air-gapped vault and one a month for a year, files every week, buckets to any second of 35 days, servers by a tag with `*`, a lock that can be removed, two legal holds, a restore test, checks, reports, a scan for malware, alarms and alerts.
2. `spare_vault`: the vault for the copies. Another account may copy into it too.
3. `warehouse_plans`: only plans, for a vault and a role that exist.

These cannot be combined: `existing_vault` with `lock`, `accept_copies_from` or `force_delete`; `lock` with `force_delete`; `role` with `managed_policy_arns`, `permissions_boundary_arn` or `include_s3`; `continuous` with more than 35 days; `arns` with `tags` in a restore test; `vault_names` with `resource_arns` in a legal hold; `only_tags` with `only_types`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. **A change makes a new vault.** | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key for the vault. With `existing_vault`, the key of that vault. | `string` | `null` | With `customer_key` |
| `existing_vault` | `{ arn }` of a vault to use in place of a new one. | `object({...})` | `null` | No |
| `plans` | Name to `{ schedules, resources = { tags, tags_like, arns, except, except_tags, except_tags_like } }`. See [Schedules](#schedules). | `map(object({...}))` | `{}` | No |
| `timezone` | Time zone of every `at`. | `string` | `"Etc/UTC"` | No |
| `lock` | `{ mode = "governance", min_days, max_days, grace_days = 3, cannot_be_undone = false }`. | `object({...})` | `null` | No |
| `stop_manual_deletion` | Nobody deletes backups by hand. | `bool` | `true` | No |
| `may_delete` | ARNs of roles and users that still may. | `list(string)` | `[]` | No |
| `accept_copies_from` | Label to `{ account_id }` or `{ organization_id }`. | `map(object({...}))` | `{}` | No |
| `air_gapped_vault` | `{ min_days = 7, max_days = 35, kms_key = { arn } }`. | `object({...})` | `null` | No |
| `legal_holds` | Label to `{ description, title, vault_names = [], resource_arns = [], made_between = { from, to } }`. Default: all backups of the vault. **A change makes a new hold.** See [Legal holds](#legal-holds). | `map(object({...}))` | `{}` | No |
| `restore_tests` | Name to `{ resource_type, every = "week", at = "05:00", on_weekday, on_day, arns = ["*"], tags = {}, except_tags = {}, from_last_days = 30, keep_hours = 1, continuous = true, settings = {} }`. | `map(object({...}))` | `{}` | No |
| `reports` | `{ bucket_name, prefix, formats = ["CSV"], about = ["backups", "copies", "restores"], accounts = [], organization_units = [], regions = [] }`. | `object({...})` | `null` | No |
| `audit` | `{ keep_days = 35, last_backup_hours = 24, in_a_plan = true, encrypted = true, no_manual_deletion = true, locked = false, other_region = false, other_account = false, only_tags = {}, only_types = [] }`. The last two limit the checks to some resources. **Paid**, needs AWS Config. | `object({...})` | `null` | No |
| `role` | `{ arn }` of your own role. | `object({...})` | `null` | No |
| `include_s3` | The role may back up S3 buckets, and each plan gets a continuous schedule. Needed for each plan with a bucket. | `bool` | `false` | No |
| `managed_policy_arns` | More policies for the role of the module. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Limits the role of the module. | `string` | `null` | No |
| `windows_vss` | Consistent backups of Windows servers. Each server needs [the VSS parts and a right](https://docs.aws.amazon.com/aws-backup/latest/devguide/windows-backups.html), or AWS makes a normal backup without an error. | `bool` | `false` | No |
| `malware_scan` | `{ scanner_role_arn, resource_types = ["ALL"], full = false }`. **Paid.** The role needs `AWSBackupGuardDutyRolePolicyForScans` and must trust `malware-protection.guardduty.amazonaws.com`. | `object({...})` | `null` | No |
| `force_delete` | Delete the vault also with backups. | `bool` | `false` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the vault. | No |
| `arn` | ARN of the vault, for `copy_to` of another call. | No |
| `plan_ids` | Name of each plan to its ID. | No |
| `plan_arns` | Name of each plan to its ARN. | No |
| `role_arn` | Role that makes the backups. Null without plans and restore tests. | No |
| `air_gapped_vault_arn` | Null without one. | No |
| `reports_role_arn` | Role of AWS that writes the reports, for the policy of the bucket. Null without `reports`. | No |
| `alarm_arns` | Alarm key to ARN. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. | No |
