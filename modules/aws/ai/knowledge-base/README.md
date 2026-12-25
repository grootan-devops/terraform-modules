# AWS Bedrock Knowledge Base Module

Creates one Amazon Bedrock knowledge base and its data sources. It reads your documents, and an app or AI agent finds the passages that
answer a question.

With only the required inputs you get an empty **managed** knowledge base, encrypted with your key, and a role that can do nothing but write
its own metrics. Add `data_sources`, and the role may read exactly these. Logs, traces, alarms and sharing are off.

> **After the apply nobody finds anything yet: a sync must run first.** The apply does not start one. See [Start a sync](#start-a-sync).
>
> **Everybody who may search finds every document**, also one that he may not open at its source. See [Who sees what](#who-sees-what).

### Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| kb
  role["module.role[0]"] -->|role_arn| kb[aws_bedrockagent_knowledge_base.this]
  s3["storage/s3/standard"] -->|"data_sources[*].s3"| source["aws_bedrockagent_data_source.this[*]"]
  web["SharePoint, websites and others"] -->|"data_sources[*].connector"| source
  app["Your app"] -->|"data_sources[*].custom"| source
  source -->|sync| kb
  kb -->|"type = vector"| store["Your vector store"]
  kb -->|"id, arn, type"| gateway[ai/agentcore/gateway]
  kb -->|retrieve_policy_json| reader[security/iam/role of the app]
  kb -->|shared_with| policy["aws_cloudcontrolapi_resource.policy[0]"]
  kb -->|"logs, tracing"| delivery["aws_cloudwatch_log_delivery.this[*]"] --> logs["Log group, X-Ray"]
  kb -->|alarms| alarms[observability/cloudwatch/alarm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_bedrockagent_knowledge_base.this` | Always | `type`, `embedding`, `store`, `image_storage`, `encryption`, `description` |
| `aws_bedrockagent_data_source.this[*]` | For each entry | `data_sources` |
| `module.role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | Unless you set `role` | The sources, the store, the models and the keys; `managed_policy_arns`, `permissions_boundary_arn` |
| `aws_cloudcontrolapi_resource.policy[0]` | With `shared_with` | `shared_with` |
| `module.log_group[0]`, `aws_cloudwatch_log_delivery*.this["logs"]` | With `logs.create` | `logs` |
| `aws_cloudwatch_log_delivery*.this["traces"]` | With `tracing` | `tracing` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |
| `terraform_data.region`, `terraform_data.source[*]` | Always | Keep the name of the role, and replace a source when AWS cannot change it |

#### Which type

| | `managed` (default) | `vector` |
| --- | --- | --- |
| Where the vectors are | AWS keeps them | In a store of yours |
| Target of an AgentCore gateway | **Yes** | No |
| Sources | S3, your app, websites, SharePoint, Confluence, OneDrive, Google Drive, Box, Dropbox, Salesforce, ServiceNow, Zendesk | S3 and your app |
| Model for the vectors | One of AWS without a charge, or yours | Yours |
| Search in several steps (`AgenticRetrieveStream`) | Yes | No |
| Sync at fixed times | Yes, `sync` | With a schedule of your own |
| Other accounts | Yes, `shared_with` | Only through a role in this account |
| What you pay | The stored documents and each search | The store, the model for each sync and each search |

**Why `managed` is the default:** AWS recommends it, there is no store to run, it costs nothing while it is empty and unused, and it is the only
type for a gateway. Take `vector` when you need your own store, other vector sizes, Lambda functions during the sync, or a Region without
`managed` ([list](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-regions.html)). The type cannot change later.

**With your own `embedding`, `managed` has no model of AWS that sorts the results again.** Say `rerankingModelType = "NONE"` in each search, or name a
reranking model of yours, and set `rerank = false` in `targets[*].knowledge_base` of `ai/agentcore/gateway`. AWS does not say what a search without it does.

#### Vector stores

For `type = "vector"`. The module creates no store: it takes the ARN, and gives the role the rights for exactly this one.

| `store` | You give | Good to know |
| --- | --- | --- |
| `s3_vectors` | `index_arn`, `kms_key_arn` | **The cheapest without load:** you pay for storage and requests only. Create it with [`storage/s3/vector`](../../storage/s3/vector/README.md) and `for_bedrock = true`. Not for hierarchical pieces with many tokens |
| `opensearch_serverless` | `collection_arn`, `index_name`, `fields` | [`analytics/opensearch/serverless`](../../analytics/opensearch/serverless/README.md) with `writer_arns = { knowledge = module.<name>.role_arn }` and `bedrock.amazonaws.com` in `network`. The index needs the engine `faiss`. See [Order with OpenSearch Serverless](#order-with-opensearch-serverless) |
| `opensearch` | `domain_arn`, `endpoint`, `index_name`, `fields` | A domain with public access: AWS does not support one in a VPC here. Allow the role in the domain too |
| `aurora` | `cluster_arn`, `database_name`, `table_name`, `secret_arn`, `secret_kms_key_arn`, `columns` | Aurora PostgreSQL with pgvector and the Data API, in the same account |
| `neptune_analytics` | `graph_arn`, `model_arn`, `invoke_arns`, `fields` | Adds a graph of people, things and how they belong together. The model builds it at each sync, which costs money. Only with S3 sources. The provider docs say that the model must be an inference profile |
| `mongodb_atlas` | `endpoint`, `database_name`, `collection_name`, `index_name`, `secret_arn`, `secret_kms_key_arn`, optional `text_index_name`, `endpoint_service_name`, `fields` | The secret has `username` and `password` |
| `pinecone` | `endpoint`, `secret_arn`, `secret_kms_key_arn`, optional `namespace`, `fields` | The secret has `apiKey` |
| `redis` | `endpoint`, `index_name`, `secret_arn`, `secret_kms_key_arn`, optional `fields` | Redis Enterprise Cloud. The secret has the login and the certificates |

- **The store and its index must exist before the apply**, with the vector size of the model. Titan Text Embeddings V2 has 1024, 512 or 256.
  [This AWS page](https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base-setup.html) shows how to make each index.
- `fields` and `columns` are the names in your index. The defaults are `embedding`, `AMAZON_BEDROCK_TEXT_CHUNK` and `AMAZON_BEDROCK_METADATA`;
  for Aurora `id`, `embedding`, `chunks` and `metadata`; for Neptune `text` and `metadata`.
- For MongoDB, Pinecone and Redis, whoever runs Terraform and whoever starts a sync, also the role of a schedule, needs
  `bedrock:AssociateThirdPartyKnowledgeBase` on `*`. The role of the module gets it for this one secret. Your data leaves AWS.

#### Order with OpenSearch Serverless

The access policy of the collection names the role, and the knowledge base takes the collection. With `writer_arns = { knowledge = module.<name>.role_arn }`
Terraform sees no order between the policy and the knowledge base. On a destroy the policy can go first, and the source then ends in `DELETE_UNSUCCESSFUL`.
To be safe, do one of these:

- Make the role with `security/iam/role`, give it to both as `role` and in `writer_arns`, and set `depends_on = [module.<collection>]` in the call of this module.
- Set `keep_vectors = true` and apply it before you destroy.

#### Data sources

Each entry of `data_sources` has exactly one of `s3`, `connector` and `custom`.

| Field | What it does | `managed` | `vector` |
| --- | --- | :---: | :---: |
| `s3.bucket_arn`, `account_id`, `kms_key_arn` | The bucket, its account when it is not yours, and its key. It must be in the same Region | Yes | Yes |
| `s3.prefixes` | Only these folders. The role may read only them | Yes | One |
| `s3.exclude_prefixes`, `include_patterns`, `exclude_patterns`, `max_file_size_mb` | More filters. Patterns are regular expressions. 500 MB by default | Yes | No |
| `s3.metadata_prefix` | Folder with a `.metadata.json` file for each document | Yes | No, next to the document |
| `s3.access_list_key`, `access_lists` | Who may see which document, see [Who sees what](#who-sees-what) | Yes | No |
| `connector` | Another system, see [Connectors](#connectors) | Yes | No |
| `custom` | Your app sends the documents with `IngestKnowledgeBaseDocuments`. No sync needed | Yes | Yes |
| `media` | Also reads `images`, `audio` and `video` | Yes | `parsing.images` |
| `sync` | `every = "day"`, `"week"` with `day = "monday"`, or `"month"` with `day = "1"` to `"28"` or `"last"`. AWS picks the hour | Yes | No |
| `max_delete_percent` | A sync that would delete more than this share of the documents deletes nothing. 15 by default, 100 turns it off | Yes | No |
| `chunking` | How a text is cut into pieces: `none`, `fixed`, `hierarchical` or `semantic`. By default AWS makes pieces of about 300 tokens | `none`, `fixed` | All |
| `parsing` | A model reads PDF files and pictures: `model_arn`, `invoke_arns`, `prompt`, `images`. Costs money for each page | No, AWS does it | Yes |
| `transformation` | Your Lambda function changes the pieces: `function_arn`, and a bucket for the files in between | No | Yes |
| `keep_vectors` | Keeps the vectors when the source is removed | No | Yes |

- `parsing.images` needs `image_storage`, a bucket for the pictures. Use another one than for the documents.
- `semantic` calls a model for each sync, which costs money.
- **An inference profile** (`embedding`, `parsing`, `neptune_analytics`) needs `invoke_arns`: the profile and every model behind it.
  `ai/bedrock` gives them as `model_invoke_arns`.
- A bucket in another account needs a bucket policy, and its key a key policy, for the output `role_arn`: `s3:ListBucket`, `s3:GetObject` and
  `kms:Decrypt`.

#### Connectors

Only with `managed`. The module writes `type`, `version`, `aclEnabled`, the secret and the certificate. Everything else goes into `settings`, as
JSON with the names of the AWS page. `connectionConfiguration` is always needed.

| `type` | Page with the settings and the content of the secret |
| --- | --- |
| `WEB` | [Websites](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-webcrawler.html). Only your own, or with permission |
| `SHAREPOINT` | [SharePoint](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-sharepoint-connect.html) |
| `ONEDRIVE` | [OneDrive](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-onedrive-connect.html) |
| `GOOGLEDRIVE` | [Google Drive](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-googledrive-connect.html) |
| `CONFLUENCE`, `CONFLUENCEONPREM` | [Confluence Cloud](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-confluence-connect.html), [Data Center](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-confluence-onprem-connect.html) |
| `BOX`, `DROPBOX` | [Box](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-box-connect.html), [Dropbox](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-dropbox-connect.html) |
| `SALESFORCE`, `SERVICENOW`, `ZENDESK` | [Salesforce](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-salesforce-connect.html), [ServiceNow](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-servicenow-connect.html), [Zendesk](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-zendesk-connect.html) |

- `secret_arn` is the ARN of a secret that you made by hand or with `security/secrets-manager`. **`settings` is saved in the state: never write a
  password or token there.** The module refuses the usual names of such fields.
- `renew_secret = true` lets the role also write the secret. Only Confluence with OAuth 2.0 and a refresh token needs it.
- `certificate` is a file in a bucket. SharePoint with `ENTRA_ID_APP_ONLY` always needs it, OneDrive needs it with `access_lists`, and Confluence Data Center can use one.
- **`access_lists` works only with these logins (`authType`):** SharePoint `ENTRA_ID_APP_ONLY`, OneDrive `ENTRA_APP_ID`, Google Drive `SERVICE_ACCOUNT`, Confluence
  `BASIC`, Confluence Data Center `BASIC` or `PERSONAL_TOKEN`, Box `CCG`, Dropbox `TEAM_ADMIN`, Salesforce `OAUTH2_WITH_JWT_BEARER`, ServiceNow and Zendesk `OAUTH2`.
  AWS refuses another one at the apply. `access_lists` can never change, so a wrong choice costs a new source.
- A system in your network needs a VPC configuration, see [What this module cannot set](#what-this-module-cannot-set).

#### Start a sync

| Way | How |
| --- | --- |
| By hand, always possible | `aws bedrock-agent start-ingestion-job --knowledge-base-id <id> --data-source-id <data_source_ids["label"]>` |
| At fixed times with `managed` | `sync`. The first run comes at the next date: start the first one by hand |
| At fixed times with `vector` | [`integration/eventbridge/scheduler`](../../integration/eventbridge/scheduler/README.md) with a `universal` target, see the complete example |
| When a file changes | An S3 event to a Lambda function that starts the sync. Not for every single file: AWS allows one start in 10 seconds |

- A sync reads only what is new, changed or deleted since the last one. **It must also run after a file is deleted**, or the text is still found.
- Look at the result with `aws bedrock-agent list-ingestion-jobs`, or turn on `logs` and the alarm `failed_documents`.

#### Search

- Give the role of the app `retrieve_policy_json`. It allows `bedrock:Retrieve` on this knowledge base only.
- `AgenticRetrieveStream` and `RetrieveAndGenerate` are not in it: AWS cannot limit them to one knowledge base, so they need `*`.
- With `managed` a search needs `managedSearchConfiguration`, with `vector` it needs `vectorSearchConfiguration`.

#### Who sees what

- **`bedrock:Retrieve` finds every document of every source.** Put documents for different readers into different knowledge bases.
- `access_lists = true` (only `managed`) also reads who may see a document. The app then names the user in each search. **AWS calls this a filter
  and not a security boundary:** the app must check who the user is. With S3 you write the lists yourself, in `s3.access_list_key`. One AWS
  page also allows them next to each document, see [Not confirmed](#not-confirmed); a document without a list is left out. [How it works](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-acl.html).
- Whoever may change data sources can read everything that the role can read, without a right on the bucket.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `managed`: `shared_with` with the exact role, and the role needs `retrieve_policy_json` in its own account. With `read_documents` also `bedrock:GetDocumentContent` and `bedrock:CheckIngestedDocumentAcl`. `vector`: not supported by AWS, so make a role here with `security/iam/role` that the other account may assume. A gateway belongs into the account of the knowledge base: it calls `GetKnowledgeBase`, which AWS does not share. Share the gateway instead |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key, bucket and store of that Region. `managed` is not in [every Region](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-regions.html) |
| Copy it to other Regions | Not supported by AWS. Make one in each Region with its own copy of the documents |

In GovCloud `managed` needs `embedding`, and has no connectors, no `access_lists`, no `shared_with` and no gateway. The module checks all but the gateway.

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| `type`, `embedding` (model, `dimensions`, `binary`), `store`, `image_storage.bucket_arn` | **New, empty knowledge base with a new ID.** All sources are made again |
| The keys and `invoke_arns` in `embedding`, `store` and `image_storage` | In place: only the role changes |
| `encryption`, `kms_key_arn` with `managed` | **New, empty knowledge base with a new ID** |
| `encryption`, `kms_key_arn` with `vector` | In place |
| Another label, another kind (`s3`, `connector`, `custom`), another `connector.type`, `access_lists` | **New data source with a new ID** |
| `chunking`, `parsing`, `transformation`, and each field in them | **New data source with a new ID** |
| `store.neptune_analytics.model_arn` | The knowledge base stays. **Every data source is new, with a new ID** |
| Everything else in `data_sources` | In place. Run a sync after it |
| `application`, `environment`, `name` | In place for the knowledge base and its sources. New role, log group and alarms |
| `description`, `tags`, `role`, `shared_with`, `logs`, `tracing`, `alarms` | In place |

**What a new one means:** the documents are safe, because they are in your bucket. But nobody finds anything until a new sync is done, and with
`vector` you pay the model again. Everything that uses the ID must be changed. **Documents of a `custom` source are not anywhere else:** your app must
send them again.

What happens to the vectors:

| | `managed` | `vector` |
| --- | --- | --- |
| A source is removed | Deleted | Deleted, or kept with `keep_vectors = true` |
| The knowledge base is destroyed | Deleted, with the stored copies of the documents | As above. **The store itself always stays** |
| `store` changes | - | Vectors in the old store are deleted or kept, as above |

`keep_vectors` must be applied before you remove the source. Kept vectors are only for reading by another app: a new source does not take them over.
**So with `keep_vectors`, each change of `chunking`, `parsing` or `transformation` leaves a second copy in your index**, which costs money. Delete it yourself. AWS does not
say if a search still finds the old copy.

#### Argument coverage

| Resource | Argument | Input |
| --- | --- | --- |
| Knowledge base | `name` | `application`, `environment`, `name` |
| | `description`, `role_arn`, `tags` | `description`, `role`, `tags` |
| | `managed_knowledge_base_configuration` | `embedding`, `encryption`, `kms_key_arn` |
| | `vector_knowledge_base_configuration` | `embedding`, `image_storage` |
| | `storage_configuration`, all eight kinds | `store` |
| | `s3_vectors_configuration.index_name`, `vector_bucket_arn` | Not used: `index_arn` says the same |
| | `audio`, `video` of the model | Not used: deprecated by AWS |
| | `kendra_`, `sql_knowledge_base_configuration` | Not covered, see below |
| Data source | `name`, `description` | The label, `description` |
| | `s3_configuration`, `managed_knowledge_base_connector_configuration` | `s3`, `connector`, `custom`, `media`, `sync`, `max_delete_percent` |
| | `confluence_`, `salesforce_`, `share_point_`, `web_configuration` | Not used: closed by AWS |
| | `data_deletion_policy` | `keep_vectors` |
| | `server_side_encryption_configuration` | `kms_key_arn` with `vector` |
| | `vector_ingestion_configuration` | `chunking`, `parsing`, `transformation`, `store.neptune_analytics` |
| All | `region`, `timeouts` | Not inputs: the Region of the provider, and its 30 minutes are enough |

#### Not covered

| Left out | Reason |
| --- | --- |
| Kendra (`KENDRA`) | Kendra is closed to new customers since June 30, 2026 |
| Tables and SQL (`SQL`, Redshift) | Current, but another thing: it turns a question into SQL, has no vectors and no documents, needs other rights in Redshift and Glue, and has no logs. It would get a module of its own |
| Confluence, SharePoint, Salesforce and websites with `vector` | AWS takes no new ones since September 30, 2026. Use `managed` |
| Bedrock Data Automation as the parser | Preview, and only in one Region |
| The store, its index and its rules | They belong to `storage/s3/vector`, `analytics/opensearch/*` and `database/rds/aurora` |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Model for pictures, sound and video with `managed` (`modelConfiguration`, multimodal storage destination: TwelveLabs Marengo) | AWS CLI, `create-knowledge-base` | Use `media`: AWS turns them into text |
| VPC configuration for a system in your network | Console or `CreateVpcConfiguration`, then its ID in `settings`. The role needs [more rights](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-vpc-configuration.html): `managed_policy_arns` | - |
| Retrieval instructions | Console or `CreateRetrievalInstruction` | - |
| Sign-in of a person for SharePoint, OneDrive, Box and Confluence (`MANAGED_OAUTH2`) | Console | Take a login for apps |
| Starting a sync | See [Start a sync](#start-a-sync) | Never forget the first one |

`shared_with` goes through the Cloud Control API (`AWS::Bedrock::KnowledgeBasePolicy`), because the provider has no resource for it.
Whoever runs Terraform needs `bedrock:PutResourcePolicy`, `bedrock:GetResourcePolicy` and `bedrock:DeleteResourcePolicy` for it, besides the rights for Cloud Control.

#### What Terraform does not show

- If a sync ran and what is in the knowledge base.
- Documents that an app sent to a `custom` source.
- A resource policy that somebody made by hand. `shared_with` replaces it.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| No sync ran | Searches find nothing | [Start a sync](#start-a-sync) |
| The role cannot read a file | The sync fails or ends with failed documents, alarm `failed_documents` | Set `kms_key_arn` and `account_id` of the bucket. In another account look at the bucket and key policy |
| A new role is not known everywhere yet | The apply fails with a missing right | Apply again. The provider waits up to 2 minutes only for some errors |
| The OpenSearch collection does not allow the role yet | `storage configuration provided is invalid` | The provider tries again for 2 minutes. If that is not enough, apply again |
| The size of the vectors does not fit the index | The sync fails | `embedding.dimensions` and the index must be equal |
| AWS adds a value to the settings of a connector | `Provider produced inconsistent result`, or a change in every plan | Write this value into `settings`. The module already does it for S3 |
| Access to the store is gone when a source is removed | `DELETE_UNSUCCESSFUL` | Give the access back, or set `keep_vectors = true` first |
| A sync deletes nothing | Old documents are still found | More than `max_delete_percent` would go. Check the source, then raise it once |
| Many sources | `inline_policies have ... characters` in the plan | AWS allows 10,240 characters, enough for some dozens of buckets and secrets. Use an own `role`, or `managed_policy_arns` for the rest |
| The key is disabled or deleted | Searches fail, and with `managed` the data is lost for ever with the key | Keep the key. `security/kms` waits before it deletes one |

#### Quotas

| Quota | `managed` | `vector` |
| --- | --- | --- |
| Knowledge bases in an account and Region | 10,000 | 100 |
| Data sources | 200, can be raised | **5** |
| Searches | 600 in a minute for one knowledge base, can be raised | 20 in a second |
| Syncs at the same time | 50 for one knowledge base | 1 for one knowledge base, 5 in the account |
| Documents | 10 TB, can be raised | 50 MB for a file, 100 GB for a sync, 1,000 files with `parsing` |
| Length of a question | 10,000 characters | 1,000 characters |

See [managed](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-quotas.html) and [all Bedrock quotas](https://docs.aws.amazon.com/general/latest/gr/bedrock.html#limits_bedrock).

### Security & Compliance Guardrails

- **The role gets only what you name:** the folders of each bucket and its account, one index, each secret, each model and each key. Only knowledge
  bases of this account and Region may use it. Three rights have `*` as the resource: `cloudwatch:PutMetricData`, limited to the namespace of knowledge
  bases, `bedrock:AssociateThirdPartyKnowledgeBase`, limited to the secret of the store, and `bedrock:GetInferenceProfile` with an inference profile, because AWS does not accept its ARN there (from the docs of the provider).
- **Secrets are never in Terraform**, only their ARNs.
- **Your documents are copied.** With `managed` AWS stores the text, the vectors and the raw files. With `vector` the text is in your store. Both can hold
  personal data: delete it at the source, then run a sync.
- For support, AWS keeps questions and results of `managed` for a short time, and looks at them only with your consent.
- With an inference profile your text can be read in another Region.

#### Encryption

| | `managed` | `vector` |
| --- | --- | --- |
| `kms_key_arn` encrypts | All stored data and the data of a sync | The data that a sync keeps for a short time |
| Who needs the key | Whoever runs Terraform: `kms:CreateGrant`, `kms:GenerateDataKey`, `kms:Decrypt` and `kms:DescribeKey`. AWS then works with a grant, the role needs nothing | The role, given by the module |
| `aws_key` | A key that AWS owns | The same |

- `logs` needs a statement for `logs.<region>.amazonaws.com` in the key policy, S3 Vectors one for `indexing.s3vectors.amazonaws.com`. The complete example
  has both.
- The key of a bucket, a secret or an index goes into the field next to it, and the role may use it only through that service.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for a knowledge base. `max_delete_percent` stops a sync that would delete too much, on by default with 15 percent (`managed`) |
| Backup and recovery | Not supported by AWS, and not needed: the documents are in your bucket, and a sync builds everything again. Turn on versions in `storage/s3/standard` (default). Keep the documents of a `custom` source yourself |
| KMS encryption | Your key by default, `aws_key` as a choice. Always encrypted |
| Encryption in transit | Always TLS to AWS. For a store or system of another company as far as it supports TLS |
| Logs | `logs`, off by default, 3 days, with your key. CloudTrail records changes |
| Alarms and alerts | `alarms`, off by default. No `alerts`: AWS documents no events for a sync |
| IAM | One role with only the named rights. `managed_policy_arns`, `permissions_boundary_arn` or an own `role` |
| Public access | Never. Every search needs IAM. An OpenSearch domain as the store must have a public address |
| High availability | Regional by design |
| Secrets | Only ARNs |
| Cost | `managed`: stored documents and searches. `vector`: the store, the model and searches. `parsing`, `semantic` and `neptune_analytics` call a model at each sync |

See [prices](https://aws.amazon.com/bedrock/pricing/).

#### Logs, traces and alarms

`logs` writes one line for each step of a sync and each document, with its address and the reason of an error. It holds names of documents, but not
their text. Find the errors with CloudWatch Logs Insights: 
`filter level = "ERROR" or event.ingestion_job_status = "FAILED" or event.connector_document_status.Status = "FAILED" or event.status in ["FAILED", "INGESTION_JOB_FAILED"]`.

`tracing` shows the steps and times of each search in X-Ray. It needs `transaction_search` in `account-settings/cloudwatch`, once per account and Region.

| Key | Metric | Fires when | Default | Type |
| --- | --- | --- | --- | --- |
| `server_errors` | `ServerErrors` | More searches in 5 minutes failed inside AWS | 0 | `managed` |
| `throttles` | `Throttles` | More searches in 5 minutes were refused | 0 | `managed` |
| `data_size` | `RawDataSize` | More GB are stored. AWS allows 10 TB | 8000 | `managed` |
| `client_errors` | `ClientErrors` | More searches in 5 minutes failed because of the caller | Only with a threshold | `managed` |
| `requests` | `Invocations` | More searches in 5 minutes, which cost money | Only with a threshold | `managed` |
| `failed_documents` | `FailedDocuments`, counted in the log | More lines in 5 minutes say that a sync or a document failed | 0, only with `logs` | Both |

- One bad document can count more than once, when several of its log lines have the level `ERROR`.
- **With your own `role` the four search alarms need `cloudwatch:PutMetricData` in it.** Without it they stay quiet, and there is no error.
- The metrics count `Retrieve`. AWS counts `AgenticRetrieveStream` only for the whole account.
- AWS documents no metrics for `vector`. The thresholds are our choice, AWS gives no numbers.
- An encrypted topic must allow `cloudwatch.amazonaws.com`, also in its key policy. The complete example shows it.

#### Not confirmed

These points are not in the AWS docs, and only the sandbox test can show them:

- If AWS fills in more values for a connector than the module sends, and so changes every plan. For S3 the values come from the tests of the provider.
  They also cover media, the schedule and no limit for deletes, but no website, custom source or other connector, and no key of yours.
- If the role in `shared_with` must already exist in the other account.
- If S3 takes `access_lists = true` without `s3.access_list_key`. One AWS page needs the list for the bucket, another one allows lists next to each document.
- What `managed` writes into the log when a whole sync fails: AWS shows only a text there. For `vector` the field is documented, and the alarm counts it.
- If AWS checks `bedrock:AssociateThirdPartyKnowledgeBase` on the role. One AWS page says to give it, so the module does.

#### Sandbox test

- Needs `eu-central-1` with access to Titan Text Embeddings V2. It creates a key, a bucket, a vector bucket, a role and three knowledge bases.
- It checks that AWS accepts both types, your key, a bucket, a website and a custom source, the schedule, logs, traces, alarms and the resource
  policy, that a second plan is empty, and that a new name keeps every ID.
- Its last step tries access lists without a list for the bucket. If only this one fails, `s3.access_list_key` is always needed: see [Not confirmed](#not-confirmed).
- **It starts no sync and searches nothing.** Do both by hand once. It does not test the other stores and connectors, because they need accounts there.
- The key stays for 7 days until AWS deletes it. The logs of a real sync stay for 3 days.

#### AWS references

- [Managed knowledge bases](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-build-managed.html), [create](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-create.html), [role](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-permissions.html), [S3](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-ds-s3.html), [sync](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-sync.html), [ingestion](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-customize-ingestion.html)
- [Vector stores](https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base-setup.html), [role](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-permissions.html), [pieces](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-chunking.html), [parsing](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-advanced-parsing.html), [Lambda](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-custom-transformation.html), [graphs](https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base-build-graphs.html)
- [Encryption](https://docs.aws.amazon.com/bedrock/latest/userguide/encryption-kb.html), [resource policies](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-cross-account.html), [metrics, logs and traces](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-managed-observability.html), [logs of vector](https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-bases-logging.html)
- [What cannot change in a data source](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-ds-update.html), [delete](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-delete.html), [closed connectors](https://docs.aws.amazon.com/bedrock/latest/userguide/data-source-connectors.html), [gateway](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-gateway-target.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-25 Bedrock knowledge bases were in none of
the AWS lists of retired services, and none of the arguments in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

A managed knowledge base that reads one bucket every day. Start the first sync by hand.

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
  region = "eu-central-1"
}

module "handbook" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "handbook"
  kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  data_sources = {
    documents = {
      s3   = { bucket_arn = "arn:aws:s3:::shop-dev-handbook" }
      sync = { every = "day" }
    }
  }
}
```

### Complete Production Example

Two knowledge bases with one key, topic and bucket:

- `handbook` is `managed`: a bucket with access lists, SharePoint, a website and documents of an app, shared with a role in another account.
- `products` is `vector` on S3 Vectors: a bucket of a partner, a model that reads pictures, and a function that adds data. A schedule starts its sync.

These cannot be combined, so they are not in one call: `store`, `image_storage`, `parsing`, `transformation`, `keep_vectors`, `hierarchical` and `semantic` with
`managed`; `shared_with`, `tracing`, `connector`, `access_lists`, `media`, `sync` and `max_delete_percent` with `vector`; `role` with `managed_policy_arns` and
`permissions_boundary_arn`; two stores.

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
  region = "eu-central-1"
}

locals {
  account_id = "111122223333"
  region     = "eu-central-1"
  models     = "arn:aws:bedrock:${local.region}::foundation-model"
  secrets    = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] },
      ]
    }

    s3vectors-indexing = {
      principals = { Service = ["indexing.s3vectors.amazonaws.com"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3vectors:${local.region}:${local.account_id}:bucket/*"] },
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "ForAnyValue:StringEquals", variable = "kms:EncryptionContextKeys", values = ["aws:s3vectors:arn", "aws:s3vectors:resource-id"] },
      ]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
  }
}

module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "handbook"
  kms_key_arn = module.kms.arn
}

module "handbook" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "handbook"
  description = "Rules and guides for the staff"
  tags        = { Team = "people" }
  type        = "managed"
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  data_sources = {
    documents = {
      description = "Files of the people team"

      s3 = {
        bucket_arn       = module.documents.arn
        account_id       = local.account_id
        kms_key_arn      = module.kms.arn
        prefixes         = ["guides/", "rules/"]
        exclude_prefixes = ["guides/drafts/"]
        include_patterns = [".*\\.pdf", ".*\\.docx"]
        exclude_patterns = [".*/~.*"]
        max_file_size_mb = 100
        metadata_prefix  = "metadata/"
        access_list_key  = "access/lists.json"
      }

      access_lists       = true
      media              = ["images"]
      sync               = { every = "day" }
      max_delete_percent = 10
      chunking           = { fixed = { max_tokens = 500, overlap_percentage = 20 } }
    }

    intranet = {
      connector = {
        type               = "SHAREPOINT"
        secret_arn         = "${local.secrets}:shop-prod-sharepoint-a1b2c3"
        secret_kms_key_arn = module.kms.arn

        certificate = {
          bucket_arn  = module.documents.arn
          key         = "certificates/sharepoint.pfx"
          kms_key_arn = module.kms.arn
        }

        settings = jsonencode({
          connectionConfiguration = {
            tenantId = "11111111-1111-4111-8111-111111111111"
            authType = "ENTRA_ID_APP_ONLY"
          }
          dataEntityConfiguration = {
            crawlFiles = true
            crawlPages = true
            siteUrls   = ["https://example.sharepoint.com/sites/people"]
          }
        })
      }

      sync = { every = "week", day = "sunday" }
    }

    website = {
      connector = {
        type = "WEB"

        settings = jsonencode({
          connectionConfiguration = { authType = "NO_AUTH", seedUrls = ["https://www.example.com/help"] }
          crawlConfiguration      = { crawlDepth = 3, syncScope = "PATH_SPECIFIC" }
        })
      }

      sync = { every = "month", day = "last" }
    }

    tickets = { custom = {} }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"

  shared_with = {
    Partner = { role_arn = "arn:aws:iam::444455556666:role/assistant", read_documents = true }
  }

  logs    = { create = true, retention_in_days = 14 }
  tracing = true

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["data_size"]
    thresholds    = { client_errors = 20, requests = 5000 }
  }
}

module "assistant_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "assistant"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"]

  inline_policies = {
    search-handbook = { json = module.handbook.retrieve_policy_json }
    search-products = { json = module.products.retrieve_policy_json }
  }
}

module "pictures" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "product-pictures"
  kms_key_arn = module.kms.arn
}

module "vectors" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/vector?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "products"
  kms_key_arn = module.kms.arn

  indexes = {
    products = { dimension = 512, distance_metric = "cosine", for_bedrock = true }
  }
}

module "products" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "products"
  type        = "vector"
  kms_key_arn = module.kms.arn

  embedding = {
    model_arn  = "${local.models}/amazon.titan-embed-text-v2:0"
    dimensions = 512
  }

  store = {
    s3_vectors = { index_arn = module.vectors.index_arns["products"], kms_key_arn = module.kms.arn }
  }

  image_storage = { bucket_arn = module.pictures.arn, kms_key_arn = module.kms.arn }

  data_sources = {
    manuals = {
      s3       = { bucket_arn = "arn:aws:s3:::partner-manuals", account_id = "444455556666", prefixes = ["en/"] }
      chunking = { fixed = {} }

      parsing = {
        model_arn = "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.amazon.nova-2-lite-v1:0"
        prompt    = "Write down all text and describe each picture in one sentence."
        images    = true

        invoke_arns = [
          "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.amazon.nova-2-lite-v1:0",
          "arn:aws:bedrock:*::foundation-model/amazon.nova-2-lite-v1:0",
        ]
      }

      transformation = {
        function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-add-product-number"
        bucket_arn   = module.documents.arn
        prefix       = "transformation"
        kms_key_arn  = module.kms.arn
      }
    }
  }

  logs   = { create = true }
  alarms = { create = true, sns_topic_arn = module.alerts.arn }
}

module "sync" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge"
  kms_key_arn = module.kms.arn

  schedules = {
    products = {
      expression = "cron(0 3 * * ? *)"

      target = {
        type  = "universal"
        input = jsonencode({ KnowledgeBaseId = module.products.id, DataSourceId = module.products.data_source_ids["manuals"] })

        universal = {
          service       = "bedrockagent"
          action        = "startIngestionJob"
          iam_actions   = ["bedrock:StartIngestionJob"]
          iam_resources = [module.products.arn]
        }
      }
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and single -. A change renames the knowledge base in place and makes a new role. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. A change renames the knowledge base in place and makes a new role. | `string` | **Required** | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and single -. A change renames the knowledge base in place and makes a new role. | `string` | **Required** | Yes |
| `tags` | Additional tags of the knowledge base, the role, the logs and the alarms. AWS has no tags for a data source. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `description` | Text about the knowledge base, at most 200 characters. | `string` | `null` | No |
| `type` | managed: AWS keeps the vectors, picks the model and takes sources such as SharePoint. vector: the vectors go into your own store. Only managed works as a target of an AgentCore gateway. A change makes a new, empty knowledge base. | `string` | `"managed"` | No |
| `encryption` | customer_key uses kms_key_arn, aws_key uses a key that AWS owns. AWS always encrypts. With managed it is for all stored data, and a change makes a new, empty knowledge base. With vector it is for the data that a sync keeps for a short time, because your store has its own key. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. It also encrypts the logs. Create it with security/kms. | `string` | `null` | No |
| `embedding` | Model that turns text into vectors. Needed with vector, optional with managed: without it AWS uses its own model. model_arn: a foundation model or inference profile. dimensions: length of a vector, always 1024 with managed; with vector it must fit your index, and null uses the default of the model. binary: smaller vectors, only with the two OpenSearch stores. invoke_arns: every ARN that a call needs, only with an inference profile; ai/bedrock gives them as model_invoke_arns. A change of model, dimensions or binary makes a new, empty knowledge base. | `object({...})` | `null` | No |
| `store` | Your vector store, only with type = "vector" and exactly one: s3_vectors, opensearch_serverless, opensearch, aurora, neptune_analytics, mongodb_atlas, pinecone or redis. The store and its index must exist. Use one index for each knowledge base. fields and columns are the names in your index or table. Secrets go in as ARNs, with secret_kms_key_arn when they have a key of yours. A change makes a new knowledge base, except for the keys and invoke_arns, which only change the role, and neptune_analytics.model_arn, which makes every data source again. The README has every field. | `object({...})` | `null` | No |
| `image_storage` | Bucket where the pictures from your documents go, only with type = "vector". Needed for parsing.images. kms_key_arn: the key of the bucket, if it has one of yours. Use another bucket than the one with the documents. Adding it, removing it or another bucket makes a new knowledge base. | `object({...})` | `null` | No |
| `data_sources` | Where the documents come from, by a label of yours. Each has exactly one of s3 (a bucket), connector (SharePoint, Confluence, a website and others, only with managed) and custom (your app sends the documents). A sync must run before anybody finds something: the apply does not start one. A new label, another kind of source, access_lists and, with chunking, parsing or transformation, every change of them make a new data source that must sync again. The README has every field. | `map(object({...}))` | `{}` | No |
| `role` | Your own role for the knowledge base, as { arn }. It must trust bedrock.amazonaws.com and allow the store, the models, the sources and the keys. With managed it also needs cloudwatch:PutMetricData, or the search alarms stay quiet without an error. By default the module makes one with exactly these rights. It can change in place. | `object({ arn = string })` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module, as ARNs. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | ARN of a policy that limits what the role of the module can do. | `string` | `null` | No |
| `shared_with` | Roles in other accounts that may search the knowledge base, by a label of yours (letters and digits). Only with type = "managed". role_arn: one exact role. read_documents: it may also read whole documents and check who may see one. The other account must allow its role the same actions. | `map(object({...}))` | `{}` | No |
| `logs` | Log of each sync and each document, off by default. It names documents and says why one failed. create turns it on, retention_in_days is 3 by default and 0 never ends. | `object({...})` | `{}` | No |
| `tracing` | Sends a trace of each search (Retrieve) to X-Ray, off by default. Only with type = "managed". Turn on transaction_search once per account and Region with account-settings/cloudwatch. | `bool` | `false` | No |
| `alarms` | CloudWatch alarms, off by default. Keys with managed: client_errors, data_size, requests, server_errors, throttles. With logs also failed_documents, the only one for vector. client_errors and requests exist only with an entry in thresholds, because only you know what is normal. disabled skips single keys, thresholds changes them. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | ID of the knowledge base, for API calls and a target of ai/agentcore/gateway. | No |
| `arn` | ARN of the knowledge base, for a target of ai/agentcore/gateway. It waits for the rights of shared_with. | No |
| `type` | managed or vector. ai/agentcore/gateway takes only managed. | No |
| `data_source_ids` | Label to the ID of each data source. A sync needs it: pass it to integration/eventbridge/scheduler, a function or a pipeline. | No |
| `retrieve_policy_json` | IAM policy that searches this knowledge base. For inline_policies of security/iam/role. | No |
| `role_arn` | Role of the knowledge base. Pass it to the policy of a bucket in another account, to the key policy of a bucket or secret, and to writer_arns of analytics/opensearch/serverless. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
