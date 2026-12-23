# AWS S3 Vectors Module

Creates an S3 vector bucket, its vector indexes and its bucket policy. A vector index stores embeddings and finds the
nearest ones, for search by meaning and for retrieval augmented generation (RAG). There is no server to run.

With only the required inputs you get an empty vector bucket, encrypted with your KMS key, with a policy that refuses
calls without TLS. Add indexes with `indexes`.

> **An index can never be changed.** Its name, `dimension`, `distance_metric`, `data_type`, non-filterable metadata
> keys (also through `for_bedrock`) and encryption are fixed. If you change one of them, rename a key or remove a key,
> Terraform **deletes the index with all its vectors**. `force_destroy = false` does not stop this. See
> [Lifecycle and Recreation](#lifecycle-and-recreation).

### Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| bucket[aws_s3vectors_vector_bucket.this]
  bucket -->|vector_bucket_name| index["aws_s3vectors_index.this[name]"]
  indexesin[indexes] --> index
  statements[policy_statements] --> policy[aws_s3vectors_vector_bucket_policy.this]
  bucket -->|vector_bucket_arn| policy
  index -->|reader_policy_json, writer_policy_json| role[security/iam/role of your app]
  index -->|index_arns| bedrock[Bedrock knowledge base]
  other[Role in another account] --> policy
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_s3vectors_vector_bucket.this` | Always | `application`, `environment`, `name`, `encryption`, `kms_key_arn`, `force_destroy` |
| `aws_s3vectors_index.this["<name>"]` | One per entry | `indexes` |
| `aws_s3vectors_vector_bucket_policy.this` | Always: the TLS deny, plus your statements | `policy_statements` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Your own KMS key, the default | `kms_key_arn`, see [Key policy](#key-policy) |
| No key to manage | `encryption = "aws_key"` |
| One index with another key, or with the key of S3 | `indexes[*].encryption` and `kms_key_arn` |
| A Bedrock knowledge base | `indexes[*].for_bedrock = true`, see [Bedrock knowledge base](#bedrock-knowledge-base) |
| An app that searches | `reader_policy_json` on its role |
| An app that loads or deletes vectors | `writer_policy_json` on its role, and `reader_policy_json` if it also searches |
| An app that makes one index for each tenant while it runs | Leave `indexes` empty: both policies then cover every index of this bucket. Creating an index needs your own `s3vectors:CreateIndex` statement |
| An app that may use one index only | Your own policy with `index_arns["<name>"]` |
| Another account | `policy_statements` |
| Calls that stay in the VPC | An interface endpoint for S3 Vectors with `network/vpc-endpoint` |

When `indexes` has entries, the two policies name exactly those indexes. Indexes that an app creates itself are then
not covered.

#### Before you create an index

| Setting | Take it from | If it is wrong |
| --- | --- | --- |
| `dimension` | The output size of your embedding model | Every write fails |
| `distance_metric` | The metric that the model recommends | Worse results |
| `non_filterable_metadata_keys` | The fields that you only read back, such as the text of a chunk | A large value does not fit the filterable limit, or you cannot filter on the field |

To change one of them later: add a second index, fill it, point the app at it, then remove the old entry. Filling it
costs the model calls again.

#### Bedrock knowledge base

A Bedrock knowledge base keeps the text of each chunk and its own data in the metadata keys `AMAZON_BEDROCK_TEXT` and
`AMAZON_BEDROCK_METADATA`. Both must be non-filterable, and they cannot be added after the index exists.
`for_bedrock = true` adds them, so 8 of the 10 keys are left for you. Use one index for each knowledge base.

`ai/bedrock` of this repository cannot use S3 Vectors yet. Create the knowledge base with
`aws_bedrockagent_knowledge_base` and `type = "S3_VECTORS"`, or in the console, and give it
`index_arns["<name>"]`.

The service role of the knowledge base, for the `documents` index of the
[complete example](#complete-production-example):

```hcl
module "bedrock_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "knowledge-bedrock"
  trusted_services = ["bedrock.amazonaws.com"]

  trust_conditions = {
    "bedrock.amazonaws.com" = {
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:bedrock:us-east-1:111122223333:knowledge-base/*"]
    }
  }

  inline_policies = {
    vectors = {
      statements = {
        Vectors = {
          actions = [
            "s3vectors:DeleteVectors", "s3vectors:GetIndex", "s3vectors:GetVectors", "s3vectors:PutVectors",
            "s3vectors:QueryVectors",
          ]
          resources = [module.vectors.index_arns["documents"]]
        }

        Key = {
          actions   = ["kms:Decrypt"]
          resources = [module.kms.arn]
        }
      }
    }

    sources = {
      statements = {
        Embed = {
          actions   = ["bedrock:InvokeModel"]
          resources = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0"]
        }

        ListSources = {
          actions   = ["s3:ListBucket"]
          resources = ["arn:aws:s3:::shop-prod-documents"]
        }

        ReadSources = {
          actions   = ["s3:GetObject"]
          resources = ["arn:aws:s3:::shop-prod-documents/*"]
        }
      }
    }
  }
}
```

- The `vectors` statements are the ones that AWS lists for this role. Instead of them, a role for every index of the
  bucket can take `reader_policy_json` and `writer_policy_json`.
- The role is in the same account as the key, so its IAM policy is enough: the key policy needs no statement for
  Bedrock. It still needs the one for `indexing.s3vectors.amazonaws.com`.
- A customer managed key on the source bucket needs `kms:Decrypt` on that key too.
- Limits of Bedrock with S3 Vectors: semantic search only, `float32` only, and at most 1 KB of your own metadata and
  35 metadata keys for each vector. Large or hierarchical chunks can reach the metadata limit.
- Not tested with a real knowledge base.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `policy_statements` with the IAM ARNs. The other account also allows the same actions in an IAM policy, and calls with the ARN of the index or bucket. With your key, the key policy allows its role `kms:Decrypt` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS. Create a second bucket there and load the vectors again |

The bucket name must be unique only in your account and Region.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_s3vectors_vector_bucket` | `vector_bucket_name` | `application`, `environment`, `name` |
| | `encryption_configuration` | `encryption`, `kms_key_arn` |
| | `force_destroy` | `force_destroy` |
| | `tags` | `tags` plus the governance tags |
| `aws_s3vectors_index` | `index_name` | Key of `indexes` |
| | `vector_bucket_name` | The bucket of the module |
| | `dimension`, `distance_metric`, `data_type` | Same name in `indexes` |
| | `metadata_configuration` | `indexes[*].non_filterable_metadata_keys`, `for_bedrock` |
| | `encryption_configuration` | `indexes[*].encryption` and `kms_key_arn`, else the bucket settings |
| | `tags` | `tags` plus the governance tags |
| `aws_s3vectors_vector_bucket_policy` | `vector_bucket_arn`, `policy` | The bucket of the module, `policy_statements` |
| All | `region` | Not an input: the provider's Region |

The provider has no data source for S3 Vectors.

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Server access logging | Console, AWS CLI `s3vectors put-vector-bucket-logging` or the API. The destination is an S3 bucket with SSE-S3 in the same account and Region, and its policy allows `logging.s3.amazonaws.com` | Turn it on if you must record each request |
| Full-text search keys | Console, or `UpdateMetadataConfiguration` on an index that exists | Needed only for hybrid search. Not confirmed that the next plan leaves the index alone: read it before you apply |
| Index mode | Console or `UpdateIndexMode`. New buckets give `ENHANCED` indexes | Keep `ENHANCED` |

#### What Terraform does not show

- Indexes that an app, the console or Bedrock "quick create" made in this bucket. They are not in the plan.
- The vectors. Terraform does not know how many an index holds before it deletes it.
- Server access logging, full-text search keys and the index mode.

### Security & Compliance Guardrails

- **Never public.** AWS always has Block Public Access on for vector buckets, and it cannot be turned off.
  `policy_statements` refuses `*` as principal.
- **No calls without TLS.** The bucket policy always denies them.
- **Your key by default.** The module checks that the key is enabled, symmetric, customer managed and in the same
  account and Region. It creates no key.
- **Losing an index is one edit away.** Read the plan: a line that destroys or replaces `aws_s3vectors_index` deletes
  vectors.

#### Key policy

The key needs one statement for the S3 Vectors service, `indexing.s3vectors.amazonaws.com`, with `kms:Decrypt`. The
[complete example](#complete-production-example) has it, for `key_policy_statements` of `security/kms`. Build its
`aws:SourceArn` from the account and `bucket/*`, not from an output of this module, or Terraform finds a cycle.

| Who | Needs on the key |
| --- | --- |
| `indexing.s3vectors.amazonaws.com` | `kms:Decrypt`, in the key policy |
| A role that reads, searches, writes or deletes vectors | `kms:Decrypt`. It is in both policy outputs |
| The role that runs Terraform | `kms:GenerateDataKey` to create the bucket, and `kms:DescribeKey` for the check |
| A role of another account | `kms:Decrypt` in the key policy and in its own IAM policy |

`indexes[*].kms_key_arn` needs the same statements on that key. Disabling or deleting a key stops reads, searches and
writes.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. `force_destroy = false` only keeps the bucket while it has indexes that this module does not manage. |
| Backup and recovery | No snapshots and no versions, and AWS Backup does not support it. Keep the source data: recovery is to create the index and load the vectors again. |
| KMS encryption | On by default with your key. `encryption = "aws_key"` uses SSE-S3. There is no `off`: AWS always encrypts. Each index can differ. |
| Encryption in transit | HTTPS endpoints, and the bucket policy denies calls without TLS. |
| Logs | The module creates no log. CloudTrail records changes to buckets and indexes; calls on vectors are data events that you turn on in your trail. Server access logging exists, but Terraform cannot set it. |
| Alarms and alerts | None. No CloudWatch metric and no EventBridge event of S3 Vectors found in the AWS docs. Count errors and latency in the app. |
| IAM | Creates no role. Gives `reader_policy_json` and `writer_policy_json` with named actions on your indexes and keys. |
| Public access | Never: Block Public Access is always on. |
| High availability | Regional and managed by AWS, designed for 99.999999999% durability. |
| Secrets | None. |
| Cost | You pay for storage, writes and queries. Vectors do not expire: your app deletes the ones it no longer needs. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of
the resources or arguments was deprecated in the provider, and S3 Vectors was on none of the AWS maintenance, sunset
or shutdown lists.

The role that runs Terraform needs `s3vectors:TagResource` in addition to the create actions, because the module always
sets tags.

## Usage Examples

### Minimal Working Example

```hcl
module "vectors" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/vector?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "knowledge"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

  indexes = {
    documents = {
      dimension       = 1024
      distance_metric = "cosine"
    }
  }
}
```

### Complete Production Example

A bucket with an index for a Bedrock knowledge base and an index for product search, a role for the search API, and
search on the product index from account `444455556666`. All IDs are placeholders. The role of the other account must
exist before you apply.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge"

  key_policy_statements = {
    s3vectors-indexing = {
      principals = { Service = ["indexing.s3vectors.amazonaws.com"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/*"] },
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ForAnyValue:StringEquals", variable = "kms:EncryptionContextKeys", values = ["aws:s3vectors:arn", "aws:s3vectors:resource-id"] },
      ]
    }

    partner-search = {
      principals = { AWS = ["arn:aws:iam::444455556666:role/partner-search"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "kms:ViaService", values = ["s3vectors.us-east-1.amazonaws.com"] },
      ]
    }
  }
}

module "vectors" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/vector?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge"
  tags        = { Team = "search" }

  encryption    = "customer_key"
  kms_key_arn   = module.kms.arn
  force_destroy = false

  indexes = {
    documents = {
      dimension       = 1024
      distance_metric = "cosine"
      for_bedrock     = true
    }

    products = {
      dimension                    = 512
      distance_metric              = "euclidean"
      data_type                    = "float32"
      non_filterable_metadata_keys = ["description", "image_url"]
      encryption                   = "customer_key"
      kms_key_arn                  = module.kms.arn
    }
  }

  policy_statements = {
    PartnerSearch = {
      principals = ["arn:aws:iam::444455556666:role/partner-search"]
      actions    = ["s3vectors:GetIndex", "s3vectors:GetVectors", "s3vectors:QueryVectors"]
      indexes    = ["products"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalAccount", values = ["444455556666"] },
      ]
    }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "search-api"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    read-vectors = {
      json = module.vectors.reader_policy_json
    }
  }
}
```

The example shows every input. These cannot be combined:

| Not together | Why |
| --- | --- |
| `encryption = "aws_key"` and `kms_key_arn`, for the bucket or an index | There is no key of yours to use |
| `indexes[*].kms_key_arn` without `indexes[*].encryption = "customer_key"` | The choice of a key must be visible |
| More than 10 non-filterable keys, or more than 8 with `for_bedrock` | Limit of AWS |

The `products` index names the same key as the bucket, only to show the two inputs. Without them it uses the bucket
settings.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the bucket name. Lowercase letters, digits and `-`. Fixed. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. Fixed, as it is part of the name. | `string` | `**Required**` | Yes |
| `name` | Last part of the bucket name. The whole name has at most 63 characters. Fixed. | `string` | `**Required**` | Yes |
| `tags` | Extra tags of the bucket and the indexes, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. Fixed. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Full ARN of your symmetric KMS key, in the same account and Region. Needed with `customer_key`, not allowed with `aws_key`. Fixed. | `string` | `null` | No |
| `indexes` | Index name to `{ dimension, distance_metric, data_type = "float32", for_bedrock = false, non_filterable_metadata_keys = [], encryption = null, kms_key_arn = null }`. **Every field is fixed**, and so is the name: a change or a removed key deletes the index with all its vectors. Names have 3 to 63 lowercase letters, digits, `.` and `-`. `dimension` 1 to 4096; `distance_metric` `cosine` or `euclidean`. | `map(object({...}))` | `{}` | No |
| `force_destroy` | `true` lets destroying the bucket delete every index and vector in it. `false` does not protect the indexes in `indexes`. | `bool` | `false` | No |
| `policy_statements` | Sid to `{ principals, actions, indexes = [], conditions = [] }`. `principals` are IAM ARNs, `actions` named `s3vectors` actions, `indexes` keys of `indexes` (empty: every index), a condition is `{ test, variable, values }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

S3 Vectors gives no `id`, so there is none.

| Name | Description | Sensitive |
| --- | --- | --- |
| `arn` | ARN of the vector bucket. Ready after the policy. | No |
| `name` | Name of the vector bucket, for API calls of the app. Ready after the policy. | No |
| `index_arns` | Index name to ARN. A Bedrock knowledge base takes one. | No |
| `reader_policy_json` | Query, get and list vectors, get the index, and `kms:Decrypt`. For `inline_policies` of `security/iam/role`. | No |
| `writer_policy_json` | Put and delete vectors, get the index, and `kms:Decrypt`. For `inline_policies` of `security/iam/role`. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| A field of an index, or `for_bedrock` | **Deletes the index and its vectors**, then creates an empty one |
| A renamed or removed key of `indexes` | **Deletes the index and its vectors** |
| `terraform destroy` | **Deletes every index of `indexes` with its vectors**, then the bucket. Fails on the bucket if it has other indexes and `force_destroy` is false |
| `application`, `environment`, `name` | **Replaces the bucket and the indexes. All vectors are lost** |
| `encryption`, `kms_key_arn` | **Replaces the bucket, and the indexes that use its settings.** With `force_destroy = false`, the apply fails on the bucket if it still has other indexes |
| `force_destroy` | Works only after an apply. Set it to `true`, apply, then destroy |
| `policy_statements`, `tags` | In place |
| A new entry in `indexes` | A new empty index. The others stay |

### What `force_destroy` protects

| | `false`, the default | `true` |
| --- | --- | --- |
| Indexes in `indexes` | **Not protected** | Not protected |
| Indexes that an app, the console or Bedrock made | The bucket cannot be deleted while they exist | Deleted with all vectors |
| Vectors that an app wrote into an index of `indexes` | **Not protected** | Not protected |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `AccessDeniedException` with KMS in the text | The key policy does not allow the S3 Vectors service, or the caller has no `kms:Decrypt` | See [Key policy](#key-policy) |
| `ValidationException` on a write | The vector has another size than `dimension`, or the metadata is too large | Check the model and the [limits](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-limitations.html) |
| A query with a filter or with metadata is denied | The role has `QueryVectors` without `GetVectors` | Attach `reader_policy_json` |
| `TooManyRequestsException` | More requests than an index takes | Write in batches, retry, or split over more indexes |
| The destroy of the bucket fails | It has indexes that the module does not manage | Delete them, or apply `force_destroy = true` first |

### Quotas

10,000 vector buckets for each Region, 10,000 indexes for each bucket, 2 billion vectors for each index, dimension 1 to
4,096, 50 metadata keys for each vector of which 10 non-filterable, and for each index 1,000 write requests or 2,500
vectors a second. See [the limits](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-limitations.html).
S3 Vectors is not in every Region.

### Sandbox test

`tests/sandbox` creates a real bucket and index with the key of S3, then a KMS key, a bucket that uses it, a bucket
policy and two more indexes, adds tags, and then checks that a second plan replaces nothing. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It costs almost nothing. It needs a Region with S3 Vectors.
- The KMS key stays in "Pending deletion" for 7 days.
- It does not test another account, vectors, or a Bedrock knowledge base.

## AWS References

- S3 Vectors: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors.html
- Indexes: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-indexes.html
- Encryption and key policy: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-data-encryption.html
- IAM actions: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-access-management.html
- Bedrock: https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base-setup.html
- Bedrock role: https://docs.aws.amazon.com/bedrock/latest/userguide/kb-permissions.html
- Server access logging: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-server-logs.html
- VPC endpoints: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-vectors-privatelink.html
