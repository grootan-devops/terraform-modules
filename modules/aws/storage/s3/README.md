# AWS S3 Bucket Module

Creates one general purpose Amazon S3 bucket with a deterministic name, mandatory SSE-KMS default
encryption with the caller's customer managed key (SSE-C blocked), versioning, all four public
access block flags, ACLs disabled, and a bucket policy that always denies non-TLS access, TLS
below 1.2 and uploads that name another encryption algorithm or key. Lifecycle rules, server
access logging to a caller-owned bucket, replication (with a role created through
`security/iam/role`), event notifications (with the Lambda invoke permission) and CloudWatch alarms
(through `observability/cloudwatch/alarm`) are optional.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
writers and readers (IAM roles with S3 and KMS permissions)
        |  HTTPS, TLS 1.2+, SSE-KMS with kms_key_arn
        v
+------------------------------------------------------------------+
| aws_s3_bucket.this  <application>-<environment>-<name>-<hash8>   |
|   ownership BucketOwnerEnforced -> public access block           |
|   -> versioning -> SSE-KMS (SSE-C blocked) -> bucket policy      |
|   -> lifecycle -> logging -> replication -> notification         |
+------------------------------------------------------------------+
   | server access logs        | replication (role from          | events
   v                           v  security/iam/role)              v
caller's SSE-S3 log bucket   destination bucket + replica key    SQS / SNS / Lambda / EventBridge

CloudWatch alarms (module.alarms, off by default): bucket_5xx_error_rate, bucket_4xx_error_rate
(with aws_s3_bucket_metric.this) and replication_failed_<rule>
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_s3_bucket.this` | Owned | Always. Global namespace (`bucket_namespace = "global"`). Name below. |
| `aws_s3_bucket_ownership_controls.this` | Owned | Always. `BucketOwnerEnforced`: ACLs disabled. |
| `aws_s3_bucket_public_access_block.this` | Owned | Always. Four flags from `public_access_block`, all `true` by default. |
| `aws_s3_bucket_versioning.this` | Owned | Always. `versioning.status`, `Enabled` by default. |
| `aws_s3_bucket_server_side_encryption_configuration.this` | Owned | Always. `kms_key_arn`, `encryption.sse_algorithm`, `blocked_encryption_types = ["SSE-C"]`. |
| `aws_s3_bucket_policy.this` | Owned | Always, because the four deny statements are always present. Authoritative. |
| `aws_s3_bucket_lifecycle_configuration.this` | Owned | `lifecycle_configuration.create` (default `true`). Authoritative. |
| `aws_s3_bucket_logging.this` | Owned | `logging.create` (default `false`). |
| `aws_s3_bucket_replication_configuration.this` | Owned | `replication.create` (default `false`). Authoritative. |
| `module.replication_role` (`security/iam/role`) | Owned child | With replication. Trusts `s3.amazonaws.com`; one inline policy. |
| `aws_s3_bucket_notification.this` | Owned | `notifications.create` (default `false`). Authoritative. |
| `aws_lambda_permission.this` | Owned | One per `notifications.lambda_functions` entry. |
| `aws_s3_bucket_metric.this` | Owned | Whole-bucket request metrics named `EntireBucket`, only while a request alarm is active. |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned child | Only when `alarms.create = true`. |
| `data.aws_kms_key.this` and `aws_caller_identity`, `aws_region`, `aws_partition` | Read | Inline key check (standard 03 section 3.3) and the plan-time bucket ARN. |
| KMS keys and key policies | Referenced | Created by the caller with `security/kms`. The module creates no key, alias, grant or key policy. |
| Log target bucket, replication destination bucket and replica key | Referenced | Names and ARNs only. |
| Notification queues, topics and functions | Referenced | ARNs only. Queue and topic policies are written by `integration/sqs` and `integration/sns`. |

Bucket name: `<application>-<environment>-<name>-<hash>`, where `<hash>` is the first 8 hex
characters of `md5("<account id>-<region>")`. The rendered `<application>-<environment>-<name>`
is at most 54 characters, so the bucket name is at most 63; a longer one fails at plan time on
`name`. `bucket.name_override` sets an exact name instead. The `Name` tag, the replication role
(`<application>-<environment>-<name>-replication`, truncated by the role module) and alarm names use
the rendered name without the hash. The account-regional namespace is not used.

Out of scope: ACLs, Object Lock, CORS, static website hosting, inventory, analytics, intelligent
tiering configuration, transfer acceleration, request payment, ABAC, metadata configuration, the
account public access block, directory buckets, access points, S3 Tables and Vectors, and data
sources for existing buckets. CloudWatch Logs delivery for access logs is not implemented (see
Logging).

The bucket sub-resources are applied one after another (the chain in the diagram), because
concurrent `PutBucket*` calls on one bucket can abort.

### Security & Compliance Guardrails

- **Encryption at rest.** Every object is encrypted with the customer managed key in `kms_key_arn`
  (SSE-KMS, or DSSE-KMS with `encryption.sse_algorithm = "aws:kms:dsse"`). There is no SSE-S3 or
  AWS managed key fallback, and SSE-C uploads are blocked (`blocked_encryption_types`). S3 Bucket
  Keys are on by default and are rejected with DSSE-KMS. S3 does not check the key when the
  encryption configuration is written, so the module checks it at plan time with postconditions on
  `data.aws_kms_key.this`: enabled, customer managed, `SYMMETRIC_DEFAULT` (S3 supports only
  symmetric keys), `ENCRYPT_DECRYPT`, in the caller's account, and in the bucket's Region (S3
  requires a same-Region key; this sixth check is an addition to standard 03 section 3.3).
- **Encryption in transit.** `DenyInsecureTransport` denies `s3:*` to every principal when
  `aws:SecureTransport` is `false`, and `DenyOutdatedTls` denies `s3:*` when `s3:TlsVersion` is
  below 1.2. These two statements are the only use of `Principal "*"` with `s3:*`; both are denies.
- **Upload encryption denies.** `DenyUnexpectedEncryptionAlgorithm` denies `s3:PutObject` when the
  request sends `x-amz-server-side-encryption` with any value other than `encryption.sse_algorithm`.
  `DenyUnexpectedKmsKey` denies `s3:PutObject` when the request sends
  `x-amz-server-side-encryption-aws-kms-key-id` with any value other than this key's ARN. A request
  without the headers is not denied and gets the bucket default. Clients that name the key must
  send the full key ARN, not the key ID or an alias. The denies use AND conditions, unlike the
  AWS example; the sandbox must confirm them (Open items). Replication writes use
  `s3:ReplicateObject`, so these denies do not block replicas arriving in a bucket that carries
  them.
- **No public exposure.** All four public access block flags default to `true`; setting one to
  `false` is an explicit opt-in. ACLs are disabled. `policy_statements` rejects a `*` principal on
  `Allow` statements and rejects `*` and `s3:*` actions.
- **Least privilege.** The replication role gets only the actions in the S3 replication guide,
  scoped to this bucket and each destination; KMS use is limited with `kms:ViaService` and
  `kms:EncryptionContext:aws:s3:arn`. The Lambda permission allows only `s3.amazonaws.com`, with
  `source_arn` set to this bucket and `source_account` to the caller's account.
- **IAM.** `permissions_boundary_arn` is passed to the replication role. The trust policy has no
  `aws:SourceAccount` or `aws:SourceArn` condition. No guardrails (SCP, RCP or deny-bans).
- **Secrets.** No input or output is secret. MFA delete is not exposed (it needs a rotating code).
- AWS reference: [S3 security best practices](https://docs.aws.amazon.com/AmazonS3/latest/userguide/security-best-practices.html).

#### Caller key policy statements

The module changes no key policy. The caller adds these when it creates keys with `security/kms`.
`Resource` is `"*"` inside a key policy, as in the AWS examples. `<bucket arn>` is
`arn:aws:s3:::<bucket name>`; with an S3 Bucket Key (the default) the encryption context is the
bucket ARN, without it the object ARN, so list both (`<bucket arn>` and `<bucket arn>/*`).

| # | Principal | Key | Actions | Conditions | When |
| --- | --- | --- | --- | --- | --- |
| KP1 | Each writer role | `kms_key_arn` | `kms:GenerateDataKey`, `kms:Decrypt` | `StringEquals kms:ViaService` = `s3.<region>.amazonaws.com`; `StringLike kms:EncryptionContext:aws:s3:arn` = bucket and objects | Every role that uploads. In-account roles can use their role policy instead (the `security/kms` root statement delegates to IAM); cross-account roles need both. |
| KP2 | Each reader role | `kms_key_arn` | `kms:Decrypt` | As KP1 | Every role that downloads. Same placement rule as KP1. |
| KP3 | The replication role (`role_arn`) | `kms_key_arn` | `kms:Decrypt` | As KP1 | Covered by the role's inline policy and root delegation; add it to the key policy only if the key does not delegate to IAM. |
| KP4 | The replication role (`role_arn`) | Each `replica_kms_key_arn` | `kms:Encrypt`, `kms:Decrypt` | `StringEquals kms:ViaService` = `s3.<destination region>.amazonaws.com`; `StringLike kms:EncryptionContext:aws:s3:arn` = destination bucket and objects | Required in the replica key's policy when the key is in another account; same-account keys are covered by the role policy. |

S3 itself needs no key policy statement for this bucket: it calls KMS as the requesting principal.
Encrypted SQS and SNS notification destinations need `s3.amazonaws.com` with `kms:GenerateDataKey`
and `kms:Decrypt` in their own key policy (see the `integration/sqs` and `integration/sns`
READMEs). For a cross-account replica, the destination bucket policy must also allow the role
`s3:ReplicateObject`, `s3:ReplicateDelete`, `s3:ReplicateTags` and
`s3:ObjectOwnerOverrideToBucketOwner`.

Example KP4 statement in the replica key's policy:

```json
{
  "Sid": "AllowS3ReplicationToEncryptReplicas",
  "Effect": "Allow",
  "Principal": { "AWS": "arn:aws:iam::111122223333:role/shop-prod-assets-replication" },
  "Action": ["kms:Encrypt", "kms:Decrypt"],
  "Resource": "*",
  "Condition": {
    "StringEquals": { "kms:ViaService": "s3.us-west-2.amazonaws.com" },
    "StringLike": {
      "kms:EncryptionContext:aws:s3:arn": [
        "arn:aws:s3:::shop-prod-assets-replica-0a1b2c3d",
        "arn:aws:s3:::shop-prod-assets-replica-0a1b2c3d/*"
      ]
    }
  }
}
```

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.9.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input; the calling stack owns the provider and
the Region. Unit tests need Terraform 1.10 or later and were run with Terraform 1.17.3.

| Child module | Purpose |
| --- | --- |
| `security/iam/role` | Creates the replication role. |
| `observability/cloudwatch/alarm` | Creates the alarms. |

## Usage Examples

### Minimal Working Example

```hcl
module "assets_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "assets"
  kms_key_arn = module.kms.arn
}
```

### Complete Production Example

```hcl
module "assets_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application              = "shop"
  environment              = "prod"
  name                     = "assets"
  kms_key_arn              = module.kms.arn
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"

  policy_statements = {
    AllowCdnRead = {
      actions = ["s3:GetObject"]
      principals = [
        {
          type        = "Service"
          identifiers = ["cloudfront.amazonaws.com"]
        },
      ]
      conditions = [
        {
          test     = "StringEquals"
          variable = "AWS:SourceArn"
          values   = ["arn:aws:cloudfront::111122223333:distribution/EDFDVBD6EXAMPLE"]
        },
      ]
    }
  }

  lifecycle_configuration = {
    rules = {
      noncurrent-versions = {
        noncurrent_version_expiration = {
          noncurrent_days           = 365
          newer_noncurrent_versions = 5
        }
      }
    }
  }

  logging = {
    create = true
    s3 = {
      target_bucket = "shop-prod-access-logs-0a1b2c3d"
    }
  }

  replication = {
    create = true
    rules = {
      dr = {
        destination_bucket_arn   = module.assets_replica.arn
        replica_kms_key_arn      = module.kms_replica_region.arn
        priority                 = 1
        replication_time_enabled = true
      }
    }
  }

  notifications = {
    create = true
    queues = {
      uploads = {
        arn           = module.uploads_queue.arn
        events        = ["s3:ObjectCreated:*"]
        filter_prefix = "uploads/"
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts_topic.arn
  }

  tags = {
    Team = "media"
  }
}
```

The queue module must list this bucket's `arn` in its `producers` before the notification is
applied. Runnable copies are in `examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. `^[a-z0-9][a-z0-9-]*$`, not starting with `xn--`, `sthree-` or `amzn-s3-demo-`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only; no default depends on it. | `string` | **Required** | Yes |
| `name` | Bucket name part. `^[a-z0-9]([a-z0-9-]*[a-z0-9])?$`. Without `bucket.name_override` the rendered name is at most 54 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID of the customer managed symmetric key in the bucket's Region. Aliases are rejected. Not nullable. | `string` | **Required** | Yes |
| `permissions_boundary_arn` | IAM policy ARN set as the replication role's permissions boundary. | `string` | `null` | No |
| `bucket` | `name_override` (`null`), `force_destroy` (`false`). | `object({...})` | `{}` | No |
| `encryption` | `sse_algorithm` (`"aws:kms"` or `"aws:kms:dsse"`), `bucket_key_enabled` (`true`; must be `false` with DSSE). | `object({...})` | `{}` | No |
| `versioning` | `status`: `"Enabled"` (default) or `"Suspended"`. | `object({...})` | `{}` | No |
| `public_access_block` | `block_public_acls`, `block_public_policy`, `ignore_public_acls`, `restrict_public_buckets`, all `true`. | `object({...})` | `{}` | No |
| `policy_statements` | Extra bucket-policy statements keyed by Sid. See below. | `map(object({...}))` | `{}` | No |
| `lifecycle_configuration` | `create` (`true`), `abort_incomplete_multipart_upload_days` (`7`; `0` removes the built-in rule), `rules` (`{}`). See below. | `object({...})` | `{}` | No |
| `logging` | `create` (`false`) and `s3` (`null`). See Logging. | `object({...})` | `{}` | No |
| `replication` | `create` (`false`) and `rules` (`{}`). See below. | `object({...})` | `{}` | No |
| `notifications` | `create` (`false`), `eventbridge` (`false`), `queues`, `topics`, `lambda_functions` (`{}`). See below. | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). See Alarms. | `object({...})` | `{}` | No |
| `tags` | Caller tags, merged under the four mandatory tags. At most 46. Keys must not start with `aws:` in any casing (reserved by AWS). With `replication.create = true` the tags also go to the replication role, so they must be valid IAM tags: keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and `_ . : / = + @ -`, keys unique ignoring case, and no case variant of `Application`, `Environment`, `Name` or `ManagedBy` (for example `name`). | `map(string)` | `{}` | No |

The spec's `lifecycle` input is named `lifecycle_configuration` because `lifecycle` is a reserved
Terraform name for module inputs.

`policy_statements` entry (key: `^[A-Za-z0-9]{1,64}$`; `DenyInsecureTransport`, `DenyOutdatedTls`,
`DenyUnexpectedEncryptionAlgorithm` and `DenyUnexpectedKmsKey` are reserved):

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `effect` | `string` | `"Allow"` | `Allow` or `Deny`. |
| `actions` | `list(string)` | Required | One or more `s3:<Action>` (partial wildcards such as `s3:Get*` allowed); `*` and `s3:*` rejected. |
| `resource_suffixes` | `list(string)` | `["/*"]` | `""` (the bucket) or a suffix starting with `/`, appended to the bucket ARN. |
| `principals` | `list(object({ type = string, identifiers = list(string) }))` | Required | Type `AWS`, `Service`, `Federated` or `CanonicalUser`, at least one identifier each; `*` only on `Deny`. |
| `conditions` | `list(object({ test = string, variable = string, values = list(string) }))` | `[]` | Each `test` and `variable` pair once. |

`lifecycle_configuration.rules` entry (key: the rule ID, 1 to 255 characters;
`abort-incomplete-multipart-uploads` is reserved):

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `enabled` | `bool` | `true` | |
| `filter` | `object({ prefix, tags, object_size_greater_than, object_size_less_than })` | `{}` (every object) | Sizes are whole bytes, greater below less. Several predicates are combined with `and`. |
| `abort_incomplete_multipart_upload_days` | `number` | `null` | At least 1; not with a tag filter. |
| `expiration` | `object({ days, date, expired_object_delete_marker })` | `null` | Exactly one form; `days` at least 1; `date` like `2027-01-01T00:00:00Z`; `expired_object_delete_marker` not with a tag filter. |
| `transitions` | `list(object({ days, date, storage_class }))` | `[]` | `days` (0 or more) or `date`, not both. |
| `noncurrent_version_expiration` | `object({ noncurrent_days, newer_noncurrent_versions })` | `null` | `noncurrent_days` at least 1; `newer_noncurrent_versions` 1 to 100. |
| `noncurrent_version_transitions` | `list(object({ noncurrent_days, newer_noncurrent_versions, storage_class }))` | `[]` | As above. |

Each rule needs at least one action. Transition storage classes: `STANDARD_IA`, `ONEZONE_IA`,
`INTELLIGENT_TIERING`, `GLACIER_IR`, `GLACIER`, `DEEP_ARCHIVE`. At most 1000 rules in total.
AWS minimum-age and minimum-size rules for transitions are left to AWS at apply.

`replication.rules` entry (key: the rule ID, `^[a-z][a-z0-9_]{0,44}$`):

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `destination_bucket_arn` | `string` | Required | `arn:<partition>:s3:::<bucket>`, not this bucket. |
| `replica_kms_key_arn` | `string` | Required | A KMS key ARN (not an ID or alias); its Region is the destination Region. |
| `priority` | `number` | Required | Unique whole number, 0 or more. |
| `enabled` | `bool` | `true` | |
| `filter` | `object({ prefix, tags })` | `{}` (every object) | |
| `delete_marker_replication` | `bool` | `false` | Not with `filter.tags`: S3 does not replicate delete markers for tag-based rules, so the combination fails at plan. |
| `storage_class` | `string` | `null` (source class) | `STANDARD`, `STANDARD_IA`, `ONEZONE_IA`, `INTELLIGENT_TIERING`, `GLACIER_IR`, `GLACIER`, `DEEP_ARCHIVE`. |
| `destination_account_id` | `string` | `null` | 12 digits; sets `account` and owner override to the destination. |
| `metrics_enabled` | `bool` | `true` | Replication metrics (billed as custom metrics); feeds `replication_failed_<rule>`. |
| `replication_time_enabled` | `bool` | `false` | S3 RTC, 15 minutes; needs `metrics_enabled`. Also sets the metrics event threshold to 15 minutes. |

Fixed on every rule: V2 filter, SSE-KMS objects selected (`sse_kms_encrypted_objects`), replica key
set. Not exposed: replica modification sync (two-way replication) and existing-object replication
(use S3 Batch Replication). Replication needs `versioning.status = "Enabled"`.

`notifications.queues`, `.topics` and `.lambda_functions` entry (key: the configuration ID,
`^[A-Za-z0-9_-]{1,64}$`, unique across the three maps):

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `arn` | `string` | Required | Standard SQS queue, standard SNS topic, or Lambda function ARN (optionally qualified), in the bucket's Region. Functions must be in the bucket's account. |
| `events` | `list(string)` | Required | One or more S3 event types: `s3:ObjectCreated:*` (`Put`, `Post`, `Copy`, `CompleteMultipartUpload`), `s3:MultipartUpload:*` (`PartUploaded`, `PartCopied`, `Aborted`), `s3:ObjectRemoved:*` (`Delete`, `DeleteMarkerCreated`), `s3:ObjectRestore:*` (`Post`, `Completed`, `Delete`), `s3:ReducedRedundancyLostObject`, `s3:Replication:*` (`OperationFailedReplication`, `OperationMissedThreshold`, `OperationReplicatedAfterThreshold`, `OperationNotTracked`), `s3:LifecycleExpiration:*` (`Delete`, `DeleteMarkerCreated`), `s3:LifecycleTransition`, `s3:IntelligentTiering`, `s3:ObjectTagging:*` (`Put`, `Delete`), `s3:ObjectAcl:Put`, `s3:ObjectAnnotation:*` (`Put`, `Delete`), `s3:ObjectRetention:Put`. |
| `filter_prefix` | `string` | `null` | Literal; no `*`. |
| `filter_suffix` | `string` | `null` | Literal; no `*`. |

Two destinations whose event types overlap must not have overlapping filters (prefix of one a
prefix of the other, and suffix likewise; an empty filter overlaps every filter). The check is
conservative. `eventbridge = true` is the route for FIFO targets and many subscribers.

Plan-time checks that combine inputs:

| Rule | Fails on |
| --- | --- |
| Rendered name at most 54 characters unless `bucket.name_override` is set | `name` |
| DSSE-KMS without S3 Bucket Keys | `encryption` |
| Replication needs `versioning.status = "Enabled"` | `replication` |
| With `replication.create = true`, every `tags` key and value uses the IAM tag character set and lengths (the tags also go to the replication role) | `tags` |
| With `replication.create = true`, `tags` keys are unique ignoring case (IAM tag keys are not case-sensitive; the tags also go to the replication role) | `tags` |
| With `replication.create = true`, no `tags` key is a case variant of `Application`, `Environment`, `Name` or `ManagedBy` (for example `name`) | `tags` |
| `delete_marker_replication = true` only on rules without `filter.tags` (tag-based rules do not support delete marker replication) | `replication` |
| `rules` set only with `create = true` (lifecycle, replication); destinations and `eventbridge` only with `notifications.create = true`; `logging.s3` with `logging.create = true` | the object |
| Alarm keys in `disabled` and `thresholds` include `replication_failed_<rule>` for each replication rule; a `replication_failed_<rule>` key is rejected while that rule has `metrics_enabled = false` | `alarms` |
| Key enabled, customer managed, symmetric, `ENCRYPT_DECRYPT`, same account, same Region | `data.aws_kms_key.this` postconditions |
| Rendered bucket policy at most 20480 bytes | `aws_s3_bucket_policy.this` precondition |
| Log target is not this bucket | `aws_s3_bucket_logging.this` precondition |
| Replication destination is not this bucket | `aws_s3_bucket_replication_configuration.this` precondition |
| Notification targets in the bucket's Region | `aws_s3_bucket_notification.this` precondition |
| Lambda functions in the bucket's account and Region | `aws_lambda_permission.this` precondition |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Bucket ID (the bucket name). | No |
| `arn` | Bucket ARN. | No |
| `name` | Bucket name. | No |
| `bucket_regional_domain_name` | Regional domain name, the bucket's endpoint. There is no separate `endpoint` output. | No |
| `kms_key_arn` | ARN of the key that encrypts the bucket, read back from the key. Never null. | No |
| `role_arn` | Replication role ARN; `null` when `replication.create` is false. | No |
| `alarm_arns` | Map of alarm key to alarm ARN. Empty when alarms are off. | No |

Outputs read only the bucket, the key and the role, never the policy, notification or replication
resources, so other modules can take `arn` (for example `integration/sqs` `producers`) without a
dependency cycle.

## Alarms

Alarms are off by default. `alarms.create = true` creates them, `alarms.disabled` skips a key and
`alarms.thresholds` overrides a threshold. With alarms on and `alarms.sns_topic_arn` null, a `check`
block warns that the alarms notify no one. Alarm names are
`<application>-<environment>-<name>-<key>`.

| Key | Metric | Dimensions | Default threshold | Settings | What to do |
| --- | --- | --- | --- | --- | --- |
| `bucket_5xx_error_rate` | `AWS/S3` `5xxErrors` | `BucketName`, `FilterId = EntireBucket` | `0.05` (5% of requests) | `Average`, period 300, 3 evaluation periods, `>=`, missing data `notBreaching` | Check client retries with backoff, spread load across prefixes (503 SlowDown), check the AWS Health Dashboard. |
| `bucket_4xx_error_rate` | `AWS/S3` `4xxErrors` | `BucketName`, `FilterId = EntireBucket` | `0.25` (25% of requests) | As above | Check CloudTrail data events or access logs for AccessDenied (IAM or KMS permissions, the TLS or encryption denies) and NoSuchKey. |
| `replication_failed_<rule>` | `AWS/S3` `OperationsFailedReplication` | `SourceBucket`, `DestinationBucket`, `RuleId` | `1` failed operation | `Sum`, period 300, 1 evaluation period, `>=`, missing data `ignore` (AWS guidance for replication metrics) | Subscribe to `s3:Replication:OperationFailedReplication` events for the reason; check the role's S3 and KMS permissions, the destination policy and versioning, and the replica key policy. |

- The two request alarms need S3 request metrics, which exist only for a bucket with a metrics
  configuration. The module creates `aws_s3_bucket_metric.this` (named `EntireBucket`, no filter)
  while either key is active. Request metrics are billed as CloudWatch custom metrics; disable both
  keys to avoid the cost. The default thresholds are module choices, not AWS figures; tune them per
  workload.
- `replication_failed_<rule>` exists for each enabled rule with `metrics_enabled = true` (the
  default). The metric is published in the source bucket's Region. Setting that key in
  `alarms.disabled` or `alarms.thresholds` for a rule with `metrics_enabled = false` fails at plan.
- Not alarmed: `ReplicationLatency`, `BytesPendingReplication` and `OperationsPendingReplication`
  are published in the destination bucket's Region, so an alarm from this stack's provider would
  never see data. Daily storage metrics (`BucketSizeBytes`, `NumberOfObjects`) have no
  workload-independent threshold. The other request metrics (request counts, bytes, latency) are
  traffic measures, not fault signals.

## Logging

- Server access logs go to S3 only: `logging.s3.target_bucket` names a bucket the caller owns, in
  the same Region, encrypted with SSE-S3. S3 cannot deliver server access logs to an SSE-KMS
  bucket, so this module's buckets cannot be log targets, and the module creates no target bucket.
- The target bucket's policy must let the logging service write. Example statement for the target:

  ```json
  {
    "Sid": "S3ServerAccessLogsPolicy",
    "Effect": "Allow",
    "Principal": { "Service": "logging.s3.amazonaws.com" },
    "Action": "s3:PutObject",
    "Resource": "arn:aws:s3:::shop-prod-access-logs-0a1b2c3d/shop-prod-assets-0a1b2c3d/*",
    "Condition": {
      "ArnLike": { "aws:SourceArn": "arn:aws:s3:::shop-prod-assets-0a1b2c3d" },
      "StringEquals": { "aws:SourceAccount": "111122223333" }
    }
  }
  ```

- Logging is off by default because it needs a destination input (standard 08 section 8.3 asks
  for logging on by default; the destination cannot be defaulted).
- CloudWatch Logs delivery is not implemented; it is pending a decision and would need CloudTrail
  data events. The `logging` object holds the S3 destination under `s3` so another destination can
  be added beside it later.

## Backup, Recovery and High Availability

- **Recovery.** Native recovery is versioning (standard 03 section 3.2): an overwritten or deleted
  object is restored by copying a previous version or deleting the delete marker. Replication to
  another Region is the cross-Region recovery path. No AWS Backup vault or plan is created.
  Existing objects are not replicated when a rule is added; use S3 Batch Replication.
- **Restore procedure.** List versions (`ListObjectVersions`), then copy the wanted version over
  the current key or remove the delete marker. Schedule a restore test per standard 08 section 8.5.
- **High availability.** S3 is a regional service that stores data across Availability Zones; it
  has no AZ setting, so there is no `ha` input. Replication is the cross-Region control.

## Quotas and Limits

| Limit | Value | Source |
| --- | --- | --- |
| Bucket name | 3 to 63 characters, lowercase letters, digits, periods, hyphens; reserved prefixes and suffixes | [Bucket naming rules](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucketnamingrules.html) |
| Bucket policy | 20 KB | Provider doc for `aws_s3_bucket_policy` (not confirmed on an AWS page in this pass) |
| Lifecycle rules | 1000 per bucket | `aws_s3_bucket_lifecycle_configuration` schema |
| Replication rules | 1000 per configuration | `aws_s3_bucket_replication_configuration` schema |
| Tags | 50 per bucket; the module takes at most 46 caller tags | Standard 12 |
| Buckets per account | Account quota, not checked at plan time | [S3 quotas](https://docs.aws.amazon.com/AmazonS3/latest/userguide/BucketRestrictions.html) |

## Lifecycle and Known Caveats

- **Recreation.** Changing `application`, `environment`, `name` or `bucket.name_override`, or the
  account or Region (the hash), recreates the bucket. A non-empty bucket cannot be destroyed
  unless `bucket.force_destroy = true` was applied first. There are no `moved` blocks; record
  recreations in `CHANGELOG.md`.
- **Authoritative sub-resources.** The policy, lifecycle, replication and notification
  configurations each replace the bucket's whole configuration. One owner per bucket.
- **Notifications order.** S3 validates every destination when the notification configuration is
  written. Apply the queue or topic policy (`integration/sqs` `producers`, `integration/sns`
  publishers) first; the module cannot depend on those modules without a cycle. The Lambda
  permission is created here, before the notification.
- **IAM eventual consistency.** Writing the replication configuration right after the role is
  created can fail; run the apply again once the role exists. A key policy that names the
  replication role, created in the same apply, can fail with an invalid-principal error; apply the
  key policy after the role exists.
- **Replica key.** S3 does not check the replica key when the replication configuration is written;
  a wrong key shows up as failed replication (`replication_failed_<rule>`).
- **Key changes.** Objects keep the key they were written with. Keep the old key enabled until
  every object is rewritten.
- **Versioning.** AWS recommends waiting 15 minutes after first enabling versioning before writing
  objects.

## References

- Provider docs (v6.75.0): `s3_bucket`, `s3_bucket_ownership_controls`,
  `s3_bucket_public_access_block`, `s3_bucket_versioning`,
  `s3_bucket_server_side_encryption_configuration`, `s3_bucket_policy`,
  `s3_bucket_lifecycle_configuration`, `s3_bucket_logging`, `s3_bucket_replication_configuration`,
  `s3_bucket_notification`, `s3_bucket_metric`, `lambda_permission`, `kms_key` (data source).
- [Using SSE-KMS](https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingKMSEncryption.html) and
  [S3 Bucket Keys](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-key.html)
- [Replicating encrypted objects](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-config-for-kms-objects.html)
  and [replication permissions](https://docs.aws.amazon.com/AmazonS3/latest/userguide/setting-repl-config-perm-overview.html)
- [Replication metrics](https://docs.aws.amazon.com/AmazonS3/latest/userguide/repl-metrics.html) and
  [S3 metrics and dimensions](https://docs.aws.amazon.com/AmazonS3/latest/userguide/metrics-dimensions.html)
- [Event notification types and destinations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/notification-how-to-event-types-and-destinations.html)
  and [filtering](https://docs.aws.amazon.com/AmazonS3/latest/userguide/notification-how-to-filtering.html)
- [S3 security best practices](https://docs.aws.amazon.com/AmazonS3/latest/userguide/security-best-practices.html)
