# Amazon OpenSearch Serverless Module

A place for search, logs or vectors (a collection) that grows and shrinks by itself, without servers to size.

With only the required inputs you get an encrypted collection of the newest generation (NextGen) that costs no compute while nobody uses it, is reached only from the networks that you name, and stops growing at 8 compute units each for writing and searching.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One collection for each kind of data. Collections of one type share a group with `existing_group` |
| Price while idle | Storage. No compute with a minimum of 0 |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `network.vpc_endpoint_ids` | `network/vpc-endpoint` `ids` | The private way in. The endpoint is for OpenSearch Serverless |
| `reader_arns[*]` | `security/iam/role` `arn` | Who may search |
| `writer_arns[*]` | `analytics/opensearch/ingestion` `role_arn`, `ai/knowledge-base` `role_arn`, `security/iam/role` `arn` | Who may write. A knowledge base writes its vectors |
| `terraform_role_arns[*]` | `security/iam/role` `arn` | The role that runs Terraform, with `indexes` |
| `existing_group.name` | `analytics/opensearch/serverless` `group_name` | Shares the limit of another collection |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the data |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `ai/knowledge-base` `store.opensearch_serverless.collection_arn`, `analytics/firehose` `destination.opensearch_serverless.collection_arn`, `analytics/opensearch/ingestion` `sink.collection.arn` |
| `endpoint` | `analytics/firehose` `destination.opensearch_serverless.endpoint`, `analytics/opensearch/ingestion` `sink.collection.endpoint` |
| `group_name` | `analytics/opensearch/serverless` `existing_group.name` |
| `index_names` | `ai/knowledge-base` `store.opensearch_serverless.index_name` |
| `name` | `analytics/opensearch/ingestion` `sink.collection.name` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `capacity.max_indexing` | `2` | `4` | `8` | `16` |
| `capacity.max_search` | `2` | `4` | `8` | `16` |
| `capacity.min_search` | `0` | `0` | `0` | `0` |
| `alarms.create` | `false` | `true` | `true` | `true` |

With a minimum of 0 the first search after a quiet time is slow. Only when somebody asks for quick answers: `min_search = 2`, which is paid all the time.

## Architecture & Managed Resources

```mermaid
flowchart LR
  key[security/kms] -->|kms_key_arn| col["aws_opensearchserverless_collection.this"]
  group["aws_opensearchserverless_collection_group.this"] -->|compute units| col
  endpoint[network/vpc-endpoint] -->|vpc_endpoint_ids| net["aws_opensearchserverless_security_policy.network"] --> col
  roles[reader_arns, writer_arns, admin_arns] --> data["aws_opensearchserverless_access_policy.data"] --> col
  tf[terraform_role_arns] --> ixpolicy["aws_opensearchserverless_access_policy.indexes"] --> ix["aws_cloudcontrolapi_resource.index[*]"] --> col
  ix -->|index_names| kb
  col -->|endpoint, arn| users[Apps, analytics/firehose, analytics/opensearch/ingestion]
  col -->|arn| kb[ai/knowledge-base]
  col --> alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_opensearchserverless_collection.this` | Always | `type`, `encryption`, `kms_key_arn`, `vector_acceleration`, `collection_name` |
| `aws_opensearchserverless_collection_group.this[0]` | Without `existing_group` | `capacity` |
| `aws_opensearchserverless_security_policy.network` | Always | `network` |
| `aws_opensearchserverless_access_policy.data[0]` | With readers, writers or admins | `reader_arns`, `writer_arns`, `admin_arns` |
| `aws_cloudcontrolapi_resource.index["<name>"]` | One per entry | `indexes` |
| `aws_opensearchserverless_access_policy.indexes[0]` | With `indexes` | `terraform_role_arns` |
| `terraform_data.index[*]` | With `indexes` | Stops a plan that would change what AWS cannot change in an index |
| `terraform_data.fixed` | Always | Stops a plan that would delete the collection |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |

### Serverless or a domain?

| | This module | [`analytics/opensearch/domain`](../domain/README.md) |
| --- | --- | --- |
| Servers | None to choose | You choose kind and number |
| Price | By use: compute units for each hour, and storage | Fixed for each server and disk |
| Without load | No compute cost, but the first request waits | The full price |
| Steady high load | Often costs more | Often costs less |
| Plugins and all APIs | [Only some](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-genref.html) | Nearly all |
| Roles of other accounts | Not supported | Supported |

### Choosing inputs

| You need | Use |
| --- | --- |
| Search in products or documents | `type = "search"` |
| Logs and events, where new data counts most | `type = "time_series"` |
| Search by meaning, or a knowledge base of Bedrock | `type = "vector"`, `network = { bedrock = true }`, an entry in [`indexes`](#indexes) with `for_bedrock = true`, and the role of [`ai/knowledge-base`](../../../ai/knowledge-base/README.md) in `writer_arns` |
| Quick answers after a pause | `capacity.min_search = 2`. It is then paid all day |
| Several small collections | `existing_group`: they share compute units |
| Load data without own code | [`analytics/firehose`](../../firehose/README.md) or [`analytics/opensearch/ingestion`](../ingestion/README.md) |

### Indexes

An index holds the documents, like a table. For a search or logs OpenSearch makes one by itself when the first document arrives, and guesses the fields. **An index with
vectors must exist before**, with the size of the vectors of your model. `indexes` makes it:

```hcl
indexes = {
  handbook = { vectors = { embedding = { dimensions = 1024 } }, for_bedrock = true }
}
terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
```

| Field of `indexes` | Default | Meaning |
| --- | --- | --- |
| The key | Required | Name of the index: lowercase letters, digits, `_` and `-` |
| `vectors` | `{}` | Field to `{ dimensions, distance = "l2", binary = false, compression = null }`. Only with `type = "vector"` |
| `vectors[*].dimensions` | Required | Length of a vector, as your model makes it, at most 16,000 |
| `vectors[*].distance` | `l2` | `l2`, `cosinesimil` or `innerproduct`. AWS recommends `l2` for Bedrock |
| `vectors[*].binary` | `false` | One bit for each number, for models with binary vectors. The distance is then always `hamming` |
| `vectors[*].compression` | `null` | `1x`, `2x`, `8x`, `16x` or `32x`. AWS takes 32x: small and cheap, and a little less exact |
| `fields` | `{}` | Other fields to their type, such as `keyword` for a filter, `text`, `date` or `float`. OpenSearch adds a field that is not here by itself |
| `for_bedrock` | `false` | Adds `AMAZON_BEDROCK_TEXT_CHUNK` and `AMAZON_BEDROCK_METADATA`, and the engine `faiss`. Call the vector field `embedding`, and `ai/knowledge-base` needs no `fields` |

**The rights of Terraform.** AWS makes an index with the rights of whoever applies. `terraform_role_arns` gives these roles the right to make, look at, change and
delete exactly the indexes in `indexes`. **They cannot read or write a document.** The right stays, because each plan looks at the index. It has its own policy, apart from
readers and writers, so that a knowledge base can wait for its index while its role is in `writer_arns`.

- Name the IAM role, not a session, and each role that plans or applies. Who is missing gets a 403 at the plan.
- These roles also need, in their own policy, `aoss:APIAccessAll` on the collection; `aoss:` `CreateIndex`, `GetIndex`, `UpdateIndex` and `DeleteIndex` on `*`,
  because AWS lets nobody limit them; and `cloudformation:` `CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`, `GetResourceRequestStatus` and `DescribeType`.
- **A private collection works too:** the module adds the service `aoss.amazonaws.com` to the network policy while there are `indexes`. This is
  [the way of AWS](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-semantic-enrichment.html#serverless-collection-network-access-permissions),
  and opens nothing to the internet.

**What can never change:** the type of a field, and everything in an index with vectors. **The plan stops**, because the only way is a new index. Add one with another name,
fill it, move your app, then remove the old one. In an index without vectors you may add fields. A field that you take away stays in AWS.

**Taking an entry out of `indexes`, or giving it another name, deletes the index with all its documents.** Read the plan.

**Two types in AWS.** The module uses `AWS::OpenSearchServerless::CollectionIndex` through Cloud Control, because the provider has no resource. The other one,
`AWS::OpenSearchServerless::Index`, sends its request to the address of the collection, and AWS describes no way for it into a private one. It also has no binary vectors
and fewer types of fields.

### Who gets in

A request needs **three** things: the network, the right in the collection, and the right in the role.

1. **Network:** a VPC endpoint of the service `aoss-data`, made with [`network/vpc-endpoint`](../../../network/vpc-endpoint/README.md), in `network.vpc_endpoint_ids`. The endpoints that `aws_opensearchserverless_vpc_endpoint` makes are for the older generation.
2. **Collection:** the role in `reader_arns`, `writer_arns` or `admin_arns`. A right is for all indexes of the collection.
3. **Role:** `user_policy_json` in its own policy.

- Rights add up. A policy that somebody made by hand for `collection/*` also counts here, and a public one opens this collection too.
- People come in with SAML or IAM Identity Center. That login exists once per account and Region: make it by hand or with `aws_opensearchserverless_security_config`, then write `saml/<account>/<provider>/group/<name>` or `iamidentitycenter/<instance>/group/<id>` here.
- `network.public = true` still needs 2 and 3. There is no access without a signature.
- **A role that also writes with Firehose or Ingestion:** `arn` and `endpoint` are ready before the rights, or Terraform would find a circle. The writer tries again until the rights are there.

### Old data

- **Time series:** set `index.data.retention` in the index or its template, for example `30d`, and `index.warm.after` for cheaper storage. This is a request to the collection, not to AWS, so Terraform cannot do it. The older lifecycle policies are left out, see [Not covered](#not-covered).
- **Search and vector:** AWS deletes nothing by itself. Delete documents or indexes in your app.

### One for many, or one each?

One group can serve many collections of the same type, and they share its compute units. Make an own group for an app that must not slow down the others, or that needs its own limit of cost. Rights and keys are always per collection.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | A VPC endpoint of that account in `network.vpc_endpoint_ids`, and a role of this account that the other one may assume. Roles of other accounts are not supported by AWS |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS. Let the writer send to two collections |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-26.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Deletion protection | `aws opensearchserverless update-collection --id <id> --deletion-protection ENABLED` | Turn it on for data that you cannot index again. A destroy then fails until it is off |
| Templates, retention and other settings of an index | Requests to `endpoint` | - |
| A new key for a collection that exists | AWS CLI. The provider would delete the collection | Make a new collection |

### Not covered

| Left out | Reason |
| --- | --- |
| The older generation (Classic) | It has no scaling to zero. NextGen is what AWS offers first |
| `role_arn`, `schema` and `type_version_id` of `aws_cloudcontrolapi_resource` | Cloud Control uses the rights of whoever applies, and the current version of the type |
| Text search by meaning with a model of AWS (`semantic_enrichment`) | It has its own price for each text, and needs more rights for every writer |
| Fields inside of fields, and own analyzers | Rare. Make such an index with a request to `endpoint` |
| `aws_opensearchserverless_vpc_endpoint` | Only for Classic |
| `aws_opensearchserverless_lifecycle_policy` | NextGen sets the retention in the index. That AWS takes these policies for NextGen is not confirmed |
| `aws_opensearchserverless_security_config` | Once per account and Region, so not next to one collection |
| Limits of the whole account | Only for Classic, and the provider has no resource for them |
| Alerts for the events "OCU Utilization" | They do not name the collection or group. Use the alarms `search_capacity` and `indexing_capacity` |

### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `application`, `environment`, `name`, `collection_name`, `type`, `encryption`, `kms_key_arn`, `existing_group` | **The plan stops**, because the collection would be deleted with its data |
| `capacity`, `network`, `reader_arns`, `writer_arns`, `admin_arns`, `alarms`, `tags`, `vector_acceleration`, `terraform_role_arns` | Changed in place |
| A new entry in `indexes`, or a new field in an index without vectors | In place |
| Any other change of an entry in `indexes` | **The plan stops** |
| Removing or renaming an entry in `indexes` | **Deletes the index with its documents** |
| Destroy | The collection and all data are gone for good |

## Security & Compliance Guardrails

- Always encrypted at rest, and TLS 1.2 or newer in transit.
- No network and no role gets in by default. A plan without any way in fails.
- `terraform_role_arns` can delete an index, and never read or write a document.
- `Resource` of `aoss:DashboardsAccessAll` is `dashboards/default`, because AWS has one for the whole account. A condition limits it to this collection.
- A key of `security/kms` needs nothing more in the same account. Who runs Terraform needs `kms:DescribeKey` and `kms:CreateGrant`; AWS uses the key through that grant.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | The provider cannot set it, see [What this module cannot set](#what-this-module-cannot-set). Changes that would delete the collection stop at plan. **A destroy deletes the data**, and so does an entry taken out of `indexes`. |
| Backup | AWS makes a snapshot every hour, only inside the collection. A deleted collection cannot come back. Admins may restore |
| Encryption | Your key by default. `encryption = "aws_key"` uses a key of AWS. It cannot be off. |
| Encryption in transit | Always. |
| Logging | OpenSearch Serverless has no log of requests. Changes of settings are in CloudTrail. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | The module makes no role. `user_policy_json` is for yours. |
| Public access | Off. Only `network.public = true` opens it, still with a signature. |
| High availability | Always in several zones. |
| Secrets | None. |
| Cost | Compute units by the hour between `min` and `max`, and storage: [prices](https://aws.amazon.com/opensearch-service/pricing/). `max` is your limit. |

### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `server_errors` | 1 in each of 5 minutes | Look at `capacity` and the AWS Health Dashboard |
| `search_errors`, `write_errors` | 1 in each of 5 minutes | Look at the request and the rights |
| `search_capacity`, `indexing_capacity` | 80 percent of `max` for 5 minutes | Raise `capacity`, or look for heavy requests |
| `search_slow`, `write_slow` | Your number of milliseconds in `thresholds` | Smaller queries, bigger batches, or more capacity |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-26: OpenSearch Serverless is on none of the AWS lists of ending services, and no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A private collection for a shop with people of the support, a second one that shares its compute units, and one with vectors: an index for a knowledge base and one for photos. The [example of `ai/knowledge-base`](../../../ai/knowledge-base/examples/main.tf) shows both ends together.

These cannot be combined: `network.public` with `vpc_endpoint_ids` or `bedrock`; `existing_group` with `capacity`; `vector_acceleration` and `indexes[*].vectors` with another `type` than `vector`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change needs a new collection, so the plan stops for a collection that exists. | `string` | `**Required**` | Yes |
| `environment` | Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change needs a new collection, so the plan stops for a collection that exists. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `collection_name` | Own name of the collection, its group and its policies, 3 to 32 lowercase letters, digits and -. Null (default) is `<application>-<environment>-<name>`. A change needs a new collection, so the plan stops for a collection that exists. | `string` | `null` | No |
| `type` | What the collection is for: search (text search of an app), time_series (logs and events) or vector (search by meaning, also for Bedrock). It can never change: the plan stops for a collection that exists. | `string` | `**Required**` | Yes |
| `vector_acceleration` | Build big vector indexes with graphics processors, only with type vector: ENABLED, DISABLED or ALLOWED. Null (default) leaves it to AWS, which has it on. It is paid by use. | `string` | `null` | No |
| `encryption` | Encryption of the data: customer_key (default) uses kms_key_arn, aws_key uses a key that AWS owns. A change needs a new collection, so the plan stops for a collection that exists. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key for the data, in the same account and Region. Needed with encryption customer_key. Create it with security/kms. A change needs a new collection, so the plan stops for a collection that exists. | `string` | `null` | With `customer_key` |
| `capacity` | Limits of the compute units (OCU) of the group, for writing (indexing) and for searching. AWS scales between them and bills each unit by the hour. min 0 (default) costs nothing without load, but the first request then waits. max is 8 each (default). Values: 0, 2, 4, 8, 16 or a multiple of 16 up to 1696; max needs 2 or more. Not with existing_group. | `object({...})` | `{}` | No |
| `existing_group` | Put the collection into the group of another call, as { name = `module.<other>.group_name` }, so that both share compute units. The group must have the same type and be NextGen. Null (default) makes an own group. A change needs a new collection, so the plan stops for a collection that exists. | `object({ name = string })` | `null` | No |
| `network` | Who reaches the collection. vpc_endpoint_ids are VPC endpoints of the service aoss-data, from network/vpc-endpoint, also of other accounts. bedrock = true lets Amazon Bedrock in, for knowledge bases. dashboards = true also opens OpenSearch Dashboards to the VPC endpoints. public = true (default false) opens all to the internet; a request then still needs a signature and a role in reader_arns, writer_arns or admin_arns. | `object({...})` | `{}` | No |
| `reader_arns` | Who may read, by label. A role of this account, or a person or group of the login as `saml/<account>/<provider>/group/<name>` or `iamidentitycenter/<instance>/group/<id>`. A role also needs user_policy_json in its own rights. Roles of other accounts are not supported by AWS. | `map(string)` | `{}` | No |
| `writer_arns` | Who may read and write, also create and change indexes, by label. The same values as reader_arns. | `map(string)` | `{}` | No |
| `admin_arns` | Who may do everything with the data, also delete indexes and restore snapshots, by label. The same values as reader_arns. | `map(string)` | `{}` | No |
| `indexes` | Indexes to make in the collection, by name. vectors: field to `{ dimensions, distance = l2, binary = false, compression }`, only with type vector. fields: other fields to their type, such as `{ status = "keyword" }`. for_bedrock = true adds the two text fields of a knowledge base and the engine that it needs. Needs terraform_role_arns. A field that exists, and an index with vectors, can never change: the plan stops. Removing an entry deletes the index with its data. | `map(object({...}))` | `{}` | No |
| `terraform_role_arns` | IAM roles that run Terraform for this collection, by label, needed with indexes. They may make, look at, change and delete the indexes in indexes, and never read or write a document. Add each role that plans or applies, also those of people. | `map(string)` | `{}` | With `indexes` |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys: server_errors, search_errors and write_errors (1 in each of 5 minutes), search_capacity and indexing_capacity (80 percent of the max of the group), and, only with an entry in thresholds, search_slow and write_slow (milliseconds). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the collection, which is also in its address. | No |
| `arn` | ARN of the collection, for destination.opensearch_serverless of analytics/firehose, sink.collection of analytics/opensearch/ingestion and store.opensearch_serverless of ai/knowledge-base. It is ready before the policies, so that a role in writer_arns can use it. | No |
| `name` | Name of the collection, for sink.collection of analytics/opensearch/ingestion. | No |
| `endpoint` | Address of the collection, https://..., for apps, analytics/firehose and analytics/opensearch/ingestion. It is ready before the network and the rights, so that a role in writer_arns can use it. | No |
| `dashboards_url` | Address of OpenSearch Dashboards. It answers only with network.dashboards = true. | No |
| `group_name` | Name of the group with the compute units, for existing_group of another call. | No |
| `index_names` | Name of each index to the same name, only when the index exists. Pass one to store.opensearch_serverless.index_name of ai/knowledge-base, and the knowledge base waits for its index. | No |
| `user_policy_json` | IAM policy that each role in reader_arns, writer_arns and admin_arns also needs. What it may do is decided by the three inputs. Attach it with inline_policies of security/iam/role. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| Error 403 | One of the [three](#who-gets-in) is missing | Look at the network first, then at both rights |
| The first request takes long | Scaling up from zero | `capacity.min_search` and `min_indexing` of 2 |
| Error 403 for an index at the first apply | The new rights are not everywhere in AWS yet | Apply again |
| Error 403 for an index at a plan | The role that runs Terraform is not in `terraform_role_arns`, or its own policy misses a right | [Indexes](#indexes) |
| An index with this name exists already | A writer was faster: OpenSearch made the index with the first document, without vectors | Delete it, apply, then start the writer |
| The plan stops with "exists with" | A changed input would delete the collection | Take it back, or make another call and index again |
| `existing_group` is refused | It is of the older generation | Use the group of another call of this module |

[Quotas](https://docs.aws.amazon.com/general/latest/gr/opensearch-service.html): 300 groups, 1,000 indexes in a collection.

### Sandbox test

`tests/sandbox` makes a key and a collection, first public with Dashboards, then only for Bedrock, with a text index that gets a new field, and a second collection with two vector indexes. How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_principal_arn=<ARN of the IAM role that runs the test>`. With another role AWS refuses the indexes.
- The key stays in "Pending deletion" for 7 days.
- It writes and searches nothing.
- **Not confirmed without AWS:** the docs show this way only with text fields, and say nothing about vectors, so the test tries both kinds of vectors in a private
  collection. AWS lists [17 Regions](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-semantic-enrichment.html#serverless-semantic-enrichment-supported-regions)
  for text search by meaning, which uses the same way. If `indexes` works in the others is open. It is also open if a plan wakes compute units that sleep.

## AWS References

- Create, and the two generations: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-create.html>
- Compute units: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-scaling.html>
- Rights on the data: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-data-access.html>
- Networks: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-network.html>
- VPC endpoints: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-vpc.html>
- Metrics: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/monitoring-cloudwatch.html>
- Vectors: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-vector-search.html>
- Index for a knowledge base: <https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base-setup.html>
