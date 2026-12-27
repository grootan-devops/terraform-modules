# Amazon S3 Express One Zone Module

A directory bucket: S3 in one zone, next to your servers, with answers in a few milliseconds and very many requests per second. For caches, machine learning and other data that you can make again.

With only the required inputs you get a private bucket with your key, a policy that refuses old TLS, and a clean-up of unfinished uploads. Nobody has access until you give it.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for each cache or set of files that you can make again |
| Price while idle | Storage, several times the price of a normal bucket |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `access_points[*].vpc.id` | `network/vpc` `id` | An entrance only for this network |
| `access_points[*].allow[*].principal_arns` | `security/iam/role` `arn` | Who may use this entrance |
| `allow[*].principal_arns` | `security/iam/role` `arn` | Roles of other accounts. Roles of this account use `writer_policy_json` |
| `inventories[*].bucket.arn` | `storage/s3/standard` `arn` | A list of all files |
| `inventories[*].bucket.kms_key.arn` | `security/kms` `arn` | Encrypts this list |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the files |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

No other module takes an output of this one yet.

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `force_destroy` | `true` | `true` | `false` | `false` |
| `alarms.create` | `false` | `true` | `true` | `true` |

`retention.delete_after_days` keeps the price low: 1 day in dev and uat, and in prod as long as the cache helps. Put it in the zone of the servers. The path is `gateway_endpoints` of `network/vpc`.

## Architecture & Managed Resources

```mermaid
flowchart LR
  key[security/kms] -->|kms_key_arn| sse["aws_s3_bucket_server_side_encryption_configuration.this"]
  bucket["aws_s3_directory_bucket.this"]
  sse --> bucket
  allow[allow] --> policy["aws_s3_bucket_policy.this"] --> bucket
  clean[retention and lifecycle_rules] --> lifecycle["aws_s3_bucket_lifecycle_configuration.this"] --> bucket
  points[access_points] --> point["aws_s3_access_point.this[label]"] --> bucket
  point --> scope["aws_s3control_directory_bucket_access_point_scope.this[label]"]
  point --> pointpolicy["aws_s3control_access_point_policy.this[label]"]
  bucket --> inventory["aws_s3_bucket_inventory.this[label]"] --> other[storage/s3/standard]
  bucket -->|reader_policy_json, writer_policy_json| role[security/iam/role]
  bucket --> alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_s3_directory_bucket.this` | Always | `zone_id`, `local_zone`, `bucket_name`, `force_destroy` |
| `aws_s3_bucket_server_side_encryption_configuration.this`, `terraform_data.kms_key` | Always, the second with `customer_key` | `encryption`, `kms_key_arn` |
| `aws_s3_bucket_policy.this` | Always | `min_tls_version`, `allow` |
| `aws_s3_bucket_lifecycle_configuration.this` | On | `retention`, `lifecycle_rules` |
| `aws_s3_access_point.this["<label>"]` | One per entry | `access_points` |
| `aws_s3control_directory_bucket_access_point_scope.this["<label>"]` | With `prefixes` or `permissions` | `access_points` |
| `aws_s3control_access_point_policy.this["<label>"]` | With `allow` | `access_points` |
| `aws_s3_bucket_inventory.this["<label>"]` | One per entry | `inventories` |
| `aws_s3_bucket_metric.this` | Off | Alarms for errors or speed. AWS bills these metrics |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |

### Express or normal S3?

| | This module | [`storage/s3/standard`](../standard/README.md) |
| --- | --- | --- |
| Where the files are | One zone. **They are lost when the zone is lost** | At least three zones |
| Speed | A few milliseconds, next to your servers | Slower |
| Price | Much more for each GB, less for each request | Less for each GB |
| Old versions, copies, locks, backup | None | Yes |
| Good for | Files that you can make again | The only copy of anything |

### Choosing inputs

| You need | Use |
| --- | --- |
| A role of this account that uses all files | `reader_policy_json` or `writer_policy_json` in its `inline_policies` |
| A role of another account | `allow`, and the same rights in its own policy |
| A role that reaches only some folders | `access_points` with `prefixes`, and **no** right on the bucket itself. With your own key the role still needs `kms:Decrypt` and `kms:GenerateDataKey` on it, as in the example |
| An entrance only for one VPC | `access_points[*].vpc` |
| Lower costs | `retention.delete_after_days`, or `lifecycle_rules` for some folders |

### The zone

`zone_id` is an ID such as `euw1-az1`. A name such as `eu-west-1a` can be another place in each account. Take the zone of your servers: other zones work too, but slower. [Zones with Express](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-express-Regions-and-Zones.html), for example `euw1-az1` and `euw1-az3` in Ireland, `euc1-az1` and `euc1-az2` in Frankfurt, `aps1-az1` and `aps1-az3` in Mumbai. The ID of a zone is in the EC2 console under "Zones".

### Rights work differently here

- An app first opens a session (`s3express:CreateSession`), which the AWS SDKs do by themselves. The rights are checked only there. A session is `ReadOnly` or `ReadWrite`, always for the whole bucket or access point.
- **There are no rights for a single folder in a policy.** Only the limits of an access point do this.
- With `access_points`, the bucket policy lets the access points of this account decide, as AWS recommends. An access point without `allow` can be used by roles of this account that have `s3express:CreateSession` on its ARN.
- An app uses the name in `access_point_names` in place of the name of the bucket.

### From a VPC

Turn on the free gateway endpoint in [`network/vpc`](../../../network/vpc/README.md): `gateway_endpoints = { s3express = { enabled = true } }`. The endpoint for S3 does not carry this traffic. Without it, servers in a private subnet need a NAT gateway.

### Inventory

The bucket that takes the lists must allow `s3express.amazonaws.com` (not `s3.amazonaws.com`) to write, and so must its key. `log_delivery` of `storage/s3/standard` does not cover this: use `policy_statements`, as the complete example does. The first list can take 48 hours.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `allow` or `access_points[*].allow`. The other role needs `s3express:CreateSession` on the ARN too, and rights on your key |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a `zone_id` and a key of that Region |
| Copy it to other Regions | Not supported by AWS. Keep the original in `storage/s3/standard` and copy from there |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25: no missing setting found for a directory bucket or its access points.

### Not covered

| Left out | Reason |
| --- | --- |
| Versions, Object Lock, replication, event messages, access logs, tags on files, website, transfer to cheaper storage, Access Grants | [Not supported by AWS](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-express-differences.html) for directory buckets |
| In a clean-up: `noncurrent_version_expiration`, `expired_object_delete_marker`, `transition`, `noncurrent_version_transition`, `transition_default_minimum_object_size`, `tag` | They need versions, cheaper storage or tags on files, which do not exist here |
| `date` in a clean-up | One fixed day. `delete_after_days` works for every file |
| `filter` of the metrics | The alarms count the whole bucket |
| `blocked_encryption_types` | It blocks SSE-C, which directory buckets do not support |
| Public access block (`public_access_block_configuration`) | Always on, and AWS does not let you change it |
| Access points on buckets of other accounts (`bucket_account_id`) | No project needs it |
| Own policy statements | A session is the only right that a bucket policy can give, and `allow` covers it |

### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `application`, `environment`, `name`, `bucket_name`, `zone_id`, `local_zone` | **The plan fails**, because a new bucket would delete the files. Make another module call and copy the files |
| `kms_key_arn` | **The plan fails.** AWS allows one key in the life of a bucket |
| `encryption` | Counts for new files. After `customer_key`, AWS still knows the old key and refuses another one |
| Label or `vpc` of an access point | A new access point |
| Everything else | Changed in place |

`ignore_changes` on the name, the zone and the redundancy, with a check, does this. Only this module changes them.

## Security & Compliance Guardrails

- Private: AWS blocks public access and ACLs here for good.
- The policy refuses sessions with TLS below `min_tls_version`.
- `LetAccessPointsDecide` names `*` as principal, but works only for access points of this account.
- `AllowCleanUp` lets the clean-up of S3 open a session that writes. AWS needs it and documents it without a limit to an account. It is there only when there is something to clean up.

### Key policy

A key of `security/kms` needs nothing more in the same account. Apps need `kms:Decrypt` and `kms:GenerateDataKey`, also for reading; the policies in the outputs have both. A role of another account must also be in the key policy. For lists with a key: `s3express.amazonaws.com` with `kms:GenerateDataKey`.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | A destroy fails while files are in the bucket. `force_destroy = true` deletes them. |
| Backup | **Not supported by AWS**: no versions, and AWS Backup does not take directory buckets. Keep the original somewhere else. |
| Encryption | Your key by default. `encryption = "aws_key"` uses keys that S3 owns. |
| Encryption in transit | Always. AWS has no HTTP here. |
| Logging | No access log. CloudTrail shows changes of the bucket. Sessions and calls for files are data events of the type `AWS::S3Express::Object`: turn them on in the trail, they cost money. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | The module makes no role. It gives you the policies. |
| Public access | Not possible. |
| High availability | **One zone only.** Copy important files to `storage/s3/standard`. |
| Secrets | None. |
| Cost | By stored GB, by request, and by each GB written and read: [prices](https://aws.amazon.com/s3/pricing/). Unfinished uploads go after 7 days. Files stay until you set `retention`. |

### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `server_errors` | 5 percent for 15 minutes | Let the app try again, and look at the AWS Health Dashboard |
| `client_errors` | 25 percent for 15 minutes | Look for missing rights or wrong names |
| `first_byte_latency` | Your threshold in milliseconds, p99 | Look if the clients are in the same zone |
| `bucket_size` | Your threshold in GiB | Set `retention` or `lifecycle_rules` |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: S3 Express is on none of the AWS lists of ending services, and nothing that this module uses is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A cache for machine learning: a role that writes, a role that sees one folder from one VPC, a partner that reads, a clean-up, a weekly list and alarms.

These cannot be combined: `encryption = "aws_key"` and `kms_key_arn`; a rule that deletes later than `retention.delete_after_days`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the bucket name. Lowercase letters, digits and -. A change fails at plan, because the files would be lost. | `string` | `**Required**` | Yes |
| `environment` | Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. Changes no default. A change fails at plan, because the files would be lost. | `string` | `**Required**` | Yes |
| `name` | Last part of the bucket name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change fails at plan, because the files would be lost. | `string` | `**Required**` | Yes |
| `tags` | Additional tags, at most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `bucket_name` | Own first part of the name in place of `<application>-<environment>-<name>`. The module always adds `--<zone_id>--x-s3`. A change fails at plan, because the files would be lost. | `string` | `null` | No |
| `zone_id` | ID of the zone, such as euw1-az1, not its name eu-west-1a: the ID is the same zone in every account. S3 Express exists only in some zones, see the README. Take the zone of your servers. A change fails at plan, because the files would be lost. | `string` | `**Required**` | Yes |
| `local_zone` | Set true when zone_id is a Local Zone. AWS must first open the Local Zone for your account. A change fails at plan, because the files would be lost. | `bool` | `false` | No |
| `force_destroy` | Delete all files when the bucket is destroyed. With false, the destroy fails while files are in the bucket. Set it and apply before the destroy. | `bool` | `false` | No |
| `encryption` | Encryption of new files: customer_key uses kms_key_arn, aws_key uses keys that S3 owns (SSE-S3). S3 always encrypts. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key. Required while encryption is customer_key. It must be symmetric and in the account and Region of the bucket. Create it with security/kms. **A bucket takes only one key in its whole life:** another key fails at plan. | `string` | `null` | With `customer_key` |
| `min_tls_version` | Oldest TLS version that a client may use: 1.2 or 1.3. HTTP does not work at all. | `string` | `"1.2"` | No |
| `allow` | Who may use the files, by label. Needed for other accounts; roles of this account can also use reader_policy_json and writer_policy_json. principal_arns are roles, users or accounts (`arn:aws:iam::<account>:root`). access is read or read_write. Express knows no rights for a single folder here: use access_points for that. | `map(object({...}))` | `{}` | No |
| `access_points` | More names for this bucket, by label, each with own limits: prefixes are the only folders it can reach, permissions the only calls, such as GetObject and ListBucket. Empty means all. vpc = { id } lets only that network in. allow works as for the bucket. A change of the label or vpc makes a new access point. | `map(object({...}))` | `{}` | No |
| `retention` | Clean-up of the whole bucket: delete_after_days deletes every file after so many days (null, the default, keeps them), and abort_uploads_after_days removes unfinished uploads (7, 0 for never). Express costs much more for each GB than normal S3, so delete what is no longer needed. | `object({...})` | `{}` | No |
| `lifecycle_rules` | Delete some files earlier, by label: delete_after_days, for files that match all of prefix (a folder with / at the end), larger_than_bytes and smaller_than_bytes. AWS cannot move files of Express to cheaper storage. | `map(object({...}))` | `{}` | No |
| `inventories` | Daily or weekly lists of all files, by label, written to a normal bucket. bucket: arn, account_id (own account by default), prefix, and kms_key = { arn } to encrypt the list with a key. That bucket and key must allow s3express.amazonaws.com, see the README. format is Parquet, ORC or CSV. fields are extra columns. | `map(object({...}))` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. disabled skips keys and thresholds changes them: server_errors and client_errors in percent, first_byte_latency in milliseconds, and bucket_size in GiB. first_byte_latency and bucket_size exist only with a threshold. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Whole name of the bucket, `<name>--<zone_id>--x-s3`. Ready when its policy and encryption are. | No |
| `arn` | ARN of the bucket, arn:aws:s3express:..., for policies of roles, and for the policy of the bucket that takes an inventory. | No |
| `reader_policy_json` | IAM policy for a role that reads and lists every file. Attach it with inline_policies of security/iam/role. | No |
| `writer_policy_json` | IAM policy for a role that reads, writes and deletes every file. Attach it with inline_policies of security/iam/role. | No |
| `access_point_names` | Label of each access point to its name, which apps use in place of the name of the bucket. | No |
| `access_point_arns` | Label of each access point to its ARN, for policies of roles. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| The create fails for the zone | The zone has no Express, or a Local Zone is not open for your account | [The zone](#the-zone) |
| A destroy fails although the bucket looks empty | Unfinished uploads count too | `force_destroy` deletes only files. Wait for the clean-up, or end the uploads with `aws s3api list-multipart-uploads` and `abort-multipart-upload` |
| `aws s3 sync` fails | It does not work with directory buckets | `aws s3 cp --recursive` |
| Access denied through an access point | Its limits, its policy or the rights of the role | Compare `prefixes`, `permissions` and `allow` |
| Access denied right after the create | IAM needs some seconds | Try again |

Quotas: 10,000 access points in an account and Region, 256 bytes for all `prefixes` of one access point, and 63 characters for the whole name of the bucket.

### Sandbox test

`tests/sandbox` makes a key and a bucket, then adds rights, an access point with limits, a rule and alarms. How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_express_zone_id=<ID of a zone with Express>` and `-var sandbox_principal_arn=<ARN of an IAM role>`.
- The key stays in "Pending deletion" for 7 days.
- It writes no file, so it does not test sessions, the clean-up or a list.

## AWS References

- What it is: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/directory-bucket-high-performance.html>
- Differences to normal buckets: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-express-differences.html>
- Names: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/directory-bucket-naming-rules.html>
- Rights: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-express-security-iam.html>
- Keys: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-express-UsingKMSEncryption.html>
- Clean-up and its rights: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/directory-buckets-objects-lifecycle.html>
- Access points: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-points-directory-buckets-policies.html>
- Metrics: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/metrics-dimensions-directory-buckets.html>
