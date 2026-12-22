# AWS S3 Vectors Module

Creates one Amazon S3 Vectors vector bucket encrypted with the caller's customer managed KMS key,
the vector indexes in it, and the vector bucket policy (TLS-only deny, one reader statement, one
writer statement and caller statements). It outputs identity policies for reader and writer roles.
It creates no alarms, because AWS documents no CloudWatch metrics for S3 Vectors (see Alarms).

Validated against Terraform 1.16.0 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
writer roles (writers)                       reader roles (readers)
  s3vectors:PutVectors, DeleteVectors          s3vectors:GetIndex, GetVectors, ListVectors,
        |                                      QueryVectors, ListIndexes
        v                                            |
+------------------------------------------------------------------+
| aws_s3vectors_vector_bucket.this  <application>-<env>-<name>     |
|   sse_type aws:kms, kms_key_arn                                  |
|   aws_s3vectors_index.this[<index name>]  (sse_type aws:kms)     |
|   aws_s3vectors_vector_bucket_policy.this                        |
+------------------------------------------------------------------+
        ^
        | kms:Decrypt (background index maintenance)
indexing.s3vectors.amazonaws.com, allowed by the caller's key policy (KP1)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_s3vectors_vector_bucket.this` | Owned | Always created. Name `<application>-<environment>-<name>`. Encrypted with `kms_key_arn` (`sse_type = "aws:kms"`). |
| `aws_s3vectors_index.this` | Owned | One per `indexes` entry. The index name is the map key. Each sets `aws:kms` with the same key explicitly. |
| `aws_s3vectors_vector_bucket_policy.this` | Owned | Always created, because the TLS-only deny is always present. Authoritative: statements added outside Terraform are removed. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_region.current`, `data.aws_partition.current` | Read | The inline key check (standard 03 section 3.3) plus a key Region check, and the parts of the bucket and index ARNs. |
| KMS key and key policy | Referenced | Created by the caller with `security/kms`. This module creates no key, alias, grant or key policy. |
| Reader and writer roles | Referenced | The module attaches nothing to any role. |

Out of scope: vectors themselves, IAM roles, VPC endpoints (`com.amazonaws.<region>.s3vectors`),
Bedrock knowledge bases, OpenSearch integration, CloudTrail trails, and the settings the provider
does not expose at v6.75.0: full-text search (`textSearchConfigurations`), index mode (`ENHANCED` or
`CLASSIC`), the bucket default index mode, and server access logging (`PutVectorBucketLogging`).
Buckets created on or after 2026-09-30 default to `ENHANCED` indexes on the AWS side.

### Security & Compliance Guardrails

- **Encryption at rest.** The bucket and every index are encrypted with the customer managed key in
  `kms_key_arn`. There is no SSE-S3 (`AES256`) fallback. Each index sets `aws:kms` explicitly,
  because the provider docs default an unset index `sse_type` to `AES256` while AWS says an index
  inherits the bucket setting. S3 Vectors accepts only the full key ARN, so key IDs and aliases are
  rejected at plan time.
- **Key check.** At plan time, postconditions on `data.aws_kms_key.this` require the key to be
  enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, in the caller's account, and in
  the bucket's Region. **Sandbox-pending:** the symmetric-only rule and multi-Region (`mrk-`) key
  support follow the AWS docs and are not yet confirmed in a sandbox.
- **Encryption in transit.** The bucket policy always starts with `DenyInsecureTransport`: a deny for
  every principal and `s3vectors:*` on the bucket and `<bucket ARN>/index/*` when
  `aws:SecureTransport` is `false`. It cannot be replaced. **Sandbox-pending:** AWS does not
  document `aws:SecureTransport` for vector bucket policies; the sandbox test checks that AWS
  accepts the statement.
- **Least privilege.** Readers get `s3vectors:GetIndex`, `GetVectors`, `ListVectors` and
  `QueryVectors` on the index ARNs and `ListIndexes` on the bucket ARN. Writers get `PutVectors` and
  `DeleteVectors` on the index ARNs. The identity JSON adds `kms:Decrypt` on the key, which AWS
  requires for every vector-level operation. No statement except the TLS deny uses `*` as a
  principal, an action or a resource, and `bucket_policy_statements` rejects `*` principals and `*`
  or `s3vectors:*` actions.
- **No public exposure.** AWS documents no block-public-access setting for vector buckets. A `*`
  principal is rejected, so the bucket cannot be made public through this module.
- **No roles, no guardrails.** The module creates no IAM role, so `permissions_boundary_arn` does not
  apply. It adds no SCP, RCP or deny-ban.
- **Secrets.** No input or output is secret.
- AWS reference: [S3 Vectors data protection and encryption](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-data-encryption.html),
  [S3 Vectors resource-based policies](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-resource-based-policies.html).

#### Caller key policy statements

The caller adds these to the key policy when it creates the key with `security/kms`. `Resource` is
`"*"` inside a key policy, as in the AWS examples. **Sandbox-pending:** the actions and condition
values follow the AWS encryption page and are not yet confirmed in a sandbox.

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| KP1 | Service `indexing.s3vectors.amazonaws.com` | `kms:Decrypt` | `StringEquals aws:SourceAccount` = your account; `ArnLike aws:SourceArn` = `arn:aws:s3vectors:<region>:<account>:bucket/*` (or this bucket's ARN); `ForAnyValue:StringEquals kms:EncryptionContextKeys` = `aws:s3vectors:arn`, `aws:s3vectors:resource-id` | `service_principals` with `source_accounts` and `source_arns`. `security/kms` cannot write the `kms:EncryptionContextKeys` condition; add it by hand if you need it |
| KP2 | Each `readers` and `writers` role | `kms:Decrypt` | `StringEquals kms:ViaService` = `s3vectors.<region>.amazonaws.com`; `ForAnyValue:StringEquals kms:EncryptionContextKeys` = `aws:s3vectors:arn`, `aws:s3vectors:resource-id` | `decrypt_only_arns` (without the conditions), or the role's own `reader_policy_json` / `writer_policy_json` for a role in this account |
| KP3 | The principal that runs Terraform | `kms:GenerateDataKey`, `kms:Decrypt` | None documented | `key_user_arns` |

Example KP1 statement:

```json
{
  "Sid": "AllowS3VectorsIndexing",
  "Effect": "Allow",
  "Principal": { "Service": "indexing.s3vectors.amazonaws.com" },
  "Action": "kms:Decrypt",
  "Resource": "*",
  "Condition": {
    "ArnLike": { "aws:SourceArn": "arn:aws:s3vectors:us-east-1:111122223333:bucket/*" },
    "StringEquals": { "aws:SourceAccount": "111122223333" },
    "ForAnyValue:StringEquals": {
      "kms:EncryptionContextKeys": ["aws:s3vectors:arn", "aws:s3vectors:resource-id"]
    }
  }
}
```

- AWS requires KP1: without it S3 Vectors cannot maintain the index in the background. No data
  source returns a key policy, so the module cannot check KP1 or KP3 at plan time; a missing
  statement fails during apply or later.
- Build KP1 from `bucket/*` or from a bucket ARN you write yourself. Do not feed this module's
  outputs into the key policy: the bucket needs the key first, so that is a dependency cycle.
- Where a statement goes: a role in this account uses its role policy (`reader_policy_json` and
  `writer_policy_json` cover `kms:Decrypt`, because the `security/kms` root statement delegates to
  IAM); the service principal needs the key policy; a principal in another account needs the key
  policy, the bucket policy and its own role policy. `security/kms` supports in-account principals
  only, so cross-account statements are written by hand.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input; the calling stack owns the provider and
the Region. It calls no child module. Unit tests use `mock_provider` and were run with Terraform
1.16.0 and provider v6.75.0.

## Usage Examples

### Minimal Working Example

```hcl
module "embeddings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3vectors?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "embeddings"
  kms_key_arn = module.kms.arn
}
```

### Complete Production Example

```hcl
module "embeddings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3vectors?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "embeddings"
  kms_key_arn = module.kms.arn

  vector_bucket = {
    force_destroy = false
  }

  indexes = {
    product-docs = {
      dimension                    = 1024
      distance_metric              = "cosine"
      non_filterable_metadata_keys = ["source_text", "source_url"]
    }
    product-images = {
      dimension       = 512
      distance_metric = "euclidean"
    }
  }

  readers = {
    search = module.search_role.arn
  }

  writers = {
    ingest = module.ingest_role.arn
  }

  bucket_policy_statements = {
    AuditRead = {
      actions = ["s3vectors:GetVectorBucket", "s3vectors:ListIndexes"]
      principals = [
        {
          type        = "AWS"
          identifiers = ["arn:aws:iam::111122223333:role/shop-prod-audit"]
        },
      ]
    }
  }

  tags = {
    Team = "search"
  }
}
```

Attach `module.embeddings.reader_policy_json` to the search role and `writer_policy_json` to the
ingest role in their own role modules. Runnable copies are in `examples/minimal` and
`examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. First part of the bucket name and the `Application` tag. `^[a-z0-9]([a-z0-9-]*[a-z0-9])?$`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only; no default depends on it. | `string` | **Required** | Yes |
| `name` | Bucket name part. Same characters as `application`. The rendered name is validated, not truncated: at most 63 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | Full ARN of the customer managed key that encrypts the bucket and every index. Key IDs and aliases are rejected (S3 Vectors needs the ARN). Not nullable. | `string` | **Required** | Yes |
| `vector_bucket` | `force_destroy` (`false`): delete every index and vector when the bucket is destroyed. | `object({...})` | `{}` | No |
| `indexes` | Map of index name to index settings. See the `indexes` fields table below. | `map(object({...}))` | `{}` | No |
| `readers` | Map of statement key to reader IAM role ARN. All roles share one `ReaderRoles` statement. Needs at least one index. | `map(string)` | `{}` | No |
| `writers` | Map of statement key to writer IAM role ARN. All roles share one `WriterRoles` statement. Needs at least one index. | `map(string)` | `{}` | No |
| `bucket_policy_statements` | Extra bucket-policy statements keyed by Sid. See the table below. | `map(object({...}))` | `{}` | No |
| `tags` | Caller tags, merged under the four mandatory tags on the bucket and every index. At most 46. | `map(string)` | `{}` | No |

`indexes` fields (the map key is the index name: 3 to 63 characters of lowercase letters, digits,
hyphens and dots, starting and ending with a letter or digit):

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `dimension` | `number` | Required | Whole number from 1 to 4096. |
| `distance_metric` | `string` | Required | `cosine` or `euclidean`. |
| `data_type` | `string` | `"float32"` | `float32` only. |
| `non_filterable_metadata_keys` | `set(string)` | `[]` | At most 10 keys, each 1 to 63 characters. An empty set omits `metadata_configuration`. |

Every index field, and the map key, is fixed at creation; changing one replaces the index.

`bucket_policy_statements` entry:

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `effect` | `string` | `"Allow"` | `Allow` or `Deny`. |
| `actions` | `list(string)` | Required | At least 1; no `*` or `s3vectors:*`. |
| `principals` | `list(object({ type = string, identifiers = list(string) }))` | Required | Type `AWS`, `Service`, `Federated` or `CanonicalUser`; at least 1 identifier in total; no `*`. |
| `conditions` | `list(object({ test = string, variable = string, values = list(string) }))` | `[]` | Each `test` and `variable` pair once. |

Each caller statement applies to the bucket ARN and `<bucket ARN>/index/*`. Keys of `readers`,
`writers` and `bucket_policy_statements` match `^[A-Za-z][A-Za-z0-9]{0,63}$` (IAM Sid characters).
`DenyInsecureTransport`, `ReaderRoles` and `WriterRoles` are reserved in `bucket_policy_statements`.
`readers` and `writers` values must match `^arn:aws[a-z-]*:iam::<12-digit account>:role/<path and name>$`.

Plan-time checks that combine inputs or read the key:

| Rule | Fails on |
| --- | --- |
| Rendered name at most 63 characters | `name` |
| `readers` or `writers` set while `indexes` is empty | `readers`, `writers` |
| Key enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, in the caller's account | `data.aws_kms_key.this` postconditions |
| Key in the bucket's Region | `data.aws_kms_key.this` postcondition |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Vector bucket ARN. The resource has no separate ID. | No |
| `arn` | Vector bucket ARN. | No |
| `name` | Vector bucket name. | No |
| `kms_key_arn` | ARN of the key that encrypts the bucket and every index, read back from the key. Never null. | No |
| `index_arns` | Map of index name to index ARN. `{}` when `indexes` is empty. | No |
| `reader_policy_json` | IAM policy JSON for reader roles: the reader actions on the indexes and bucket, and `kms:Decrypt` on the key. `null` when `indexes` is empty. | No |
| `writer_policy_json` | IAM policy JSON for writer roles: `PutVectors` and `DeleteVectors` on the indexes, and `kms:Decrypt` on the key. `null` when `indexes` is empty. | No |

There is no `endpoint` output (the service has no per-bucket endpoint) and no `alarm_arns` output
(no alarms, see below). The policies use bucket and index ARNs built from the partition, Region,
account and names, so they are known at plan time.

## Alarms

**None.** AWS documents no CloudWatch metrics for S3 Vectors: the S3 Vectors user guide covers
logging with CloudTrail (management and data events) and server access logging to an S3 general
purpose bucket, not CloudWatch metrics. The module therefore has no `alarms` input and no
`alarm_arns` output. This is an open item against the rule that every resource with AWS metrics
gets alarms; it will be revisited when AWS publishes metrics. To watch the bucket today, send
CloudTrail data events for S3 Vectors to CloudWatch Logs with a separate trail module.

## Backup, Recovery and High Availability

- **Backup exemption.** AWS Backup does not list S3 Vectors as a supported resource type, so the
  module creates no vault or plan (standard 03 section 3.2). AWS states 11 nines of durability for
  vector data. Recovery is re-ingesting the vectors from their source data.
- **Restore procedure.** Recreate the index (same name, dimension, metric and metadata keys) and
  re-run the ingestion pipeline that calls `PutVectors`.
- **High availability.** S3 Vectors is a regional service and the provider has no multi-AZ argument,
  so there is no `ha` input.

## Quotas and Limits

| Limit | Value | Source |
| --- | --- | --- |
| Vector bucket name | 3 to 63 characters, unique per account and Region | [Vector bucket naming](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-buckets-naming.html) |
| Index name | 3 to 63 characters, unique per bucket | [Vector indexes](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-indexes.html) |
| Vector buckets per Region per account | 10,000 | [Limitations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-limitations.html) |
| Indexes per bucket | 10,000 | [Limitations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-limitations.html) |
| Vectors per index | 2 billion | [Limitations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-limitations.html) |
| Dimension | 1 to 4096 | [CreateIndex](https://docs.aws.amazon.com/AmazonS3/latest/API/API_S3VectorBuckets_CreateIndex.html) |
| Non-filterable metadata keys | 10 per index, 1 to 63 characters each | [MetadataConfiguration](https://docs.aws.amazon.com/AmazonS3/latest/API/API_S3VectorBuckets_MetadataConfiguration.html) |
| Tags | 50 per resource; the module takes at most 46 caller tags | Standard 12 |

Bucket and index counts are account quotas and are not checked at plan time. The limitations page
does not say which limits are adjustable. Bucket policy size limits are not documented.

## Lifecycle and Known Caveats

- **Recreation.** The bucket name, its encryption and every index field are fixed at creation.
  Changing `name`, `application`, `environment` or `kms_key_arn` replaces the bucket and every
  index; changing an index field or renaming an `indexes` key replaces that index. Replacing an
  index deletes its vectors. There are no `moved` blocks; record recreations in `CHANGELOG.md`.
- **Key change.** Use a new module instance for a new key and migrate the vectors, rather than
  changing `kms_key_arn` in place.
- **force_destroy.** Default `false`: a bucket that still has indexes cannot be destroyed. Setting it
  to `true` takes effect only after an apply; it has no effect in the same run that replaces or
  destroys the bucket.
- **Authoritative bucket policy.** Statements added outside Terraform are removed on the next
  apply. Use `bucket_policy_statements`.
- **IAM eventual consistency.** A bucket policy that names a role created in the same apply can fail
  with an invalid-principal error. Run the apply again once the role exists.
- **Same key everywhere.** Every index uses the bucket key. Per-index keys are not supported.

## References

- Provider docs (v6.75.0): `s3vectors_vector_bucket`, `s3vectors_index`,
  `s3vectors_vector_bucket_policy`, `kms_key`, `caller_identity`, `region` and `partition` (data
  sources).
- [S3 Vectors data protection and encryption](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-data-encryption.html)
- [S3 Vectors access management](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-access-management.html)
  and [resource-based policy examples](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-resource-based-policies.html)
- [S3 Vectors logging with CloudTrail](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-logging.html)
- [Actions, resources and condition keys for S3 Vectors](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazons3vectors.html)
- [CreateVectorBucket](https://docs.aws.amazon.com/AmazonS3/latest/API/API_S3VectorBuckets_CreateVectorBucket.html)
  and [CreateIndex](https://docs.aws.amazon.com/AmazonS3/latest/API/API_S3VectorBuckets_CreateIndex.html)
