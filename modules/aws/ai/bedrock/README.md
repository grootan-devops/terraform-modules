# AWS Bedrock Module

Creates an Amazon Bedrock guardrail that screens model inputs and outputs, an optional knowledge
base that retrieves from S3 documents into an existing OpenSearch Serverless vector index, optional
application inference profiles that track usage and cost per model, and optional invocation logging to
an encrypted CloudWatch log group. The guardrail is always created; everything else is off by default.
To run an agent on these resources, use [`ai/bedrock-agentcore`](../bedrock-agentcore/README.md).

Spec: [docs/superpowers/specs/aws/ml-bedrock.md](../../../../docs/superpowers/specs/aws/ml-bedrock.md).

### Architecture & Managed Resources

| Resource | Switch | Purpose |
| --- | --- | --- |
| `aws_bedrock_guardrail` | always | Content filters, PII, denied topics, blocked words, profanity list |
| `aws_bedrock_guardrail_version` | `guardrail.create_version` | Immutable version for invocation |
| `aws_bedrockagent_knowledge_base` | `knowledge_base.create` | Vector knowledge base on OpenSearch Serverless |
| `aws_bedrockagent_data_source` | `knowledge_base.create` | S3 source with fixed-size chunking and SSE-KMS |
| `aws_bedrock_inference_profile` | one per `inference_profiles` key | Application inference profile for one model |
| `aws_bedrock_model_invocation_logging_configuration` | `invocation_logging.create` | Account-wide invocation logging |
| Log group (`observability/cloudwatch/log-group`) | `invocation_logging.create` | `/aws/bedrock/<rendered name>`, KMS, retention |

- Owned: the resources above. Referenced: the embedding and foundation models, the Bedrock service
  roles, the OpenSearch Serverless collection and its policies, the S3 bucket, and the KMS key.
- Names: `<application>-<environment>-<name>`, at most 50 characters (the guardrail limit), with
  letters, digits, hyphens and underscores.
- Tags: the four mandatory tags and `tags` on the guardrail, knowledge base, inference profiles and log
  group. Activate them as cost allocation tags in the billing account to split Bedrock cost by profile.
- Outputs `id`, `arn` and `name` describe the guardrail, which is always created.
- Region: the stack's provider. Bedrock model availability differs by Region; check the model and
  guardrail support list before you choose one.
- HA: Bedrock is regional. Use a second Region with its own stack for failover, and point clients at
  the version and knowledge base of the Region they call.
- Logging: the invocation log group is owned by the module and encrypted with the caller's key. The
  invocation logging setting is account-wide and replaces any other setting in the Region.
- Backup: none. The guardrail and knowledge base are configuration. The documents stay in the
  caller's versioned S3 bucket, and the vector index is rebuilt by re-ingestion.
- Alarms: not offered in this first release. Watch the guardrail intervention and Bedrock throttling
  metrics in CloudWatch through the stack's alarm module. A follow-up release can add them.

### Security & Compliance Guardrails

- `kms_key_arn` is required and checked inline (enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, same account). Aliases are rejected.
- Guardrail `PROMPT_ATTACK` filters inputs only, so its output strength must be `NONE`. PII types and
  actions, filter types and strengths, topic and word limits are checked at plan time.
- Prompts and responses are sensitive. Invocation logging records text by default when enabled. Keep
  the retention short for prompts that hold customer data, and restrict who can read the log group.
  Image and embedding logging are off.
- The knowledge base role needs `s3:GetObject` and `s3:ListBucket` on the source bucket, the
  `aoss:APIAccessAll` action on the collection, `bedrock:InvokeModel` on the embedding model, and
  `kms:Decrypt` on the key. The collection's data access policy must grant the same role index
  access. Those policies are the caller's.
- The invocation role needs `logs:CreateLogStream` and `logs:PutLogEvents` on the log group, and
  `bedrock.amazonaws.com` as the trusted principal.
- Callers of an inference profile need `bedrock:InvokeModel` on the profile and on the foundation model
  in every Region it routes to. `inference_profile_invoke_arns` lists them. Inference profiles hold no
  customer data and take no KMS key.
- Callers of the guardrail need `bedrock:ApplyGuardrail` on it and `kms:Decrypt` on the key.
- Key policy statements for the caller's `security/kms` key: principal `bedrock.amazonaws.com`
  with `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey*`, `kms:DescribeKey`, conditioned on
  `aws:SourceAccount`; `logs.<region>.amazonaws.com` with `kms:Encrypt`, `kms:Decrypt`,
  `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey`, conditioned on
  `kms:EncryptionContext:aws:logs:arn` matching the log group.
- Sources: [Amazon Bedrock guardrails](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails.html),
  [Knowledge bases](https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base.html),
  [Model invocation logging](https://docs.aws.amazon.com/bedrock/latest/userguide/model-invocation-logging.html),
  [Bedrock quotas](https://docs.aws.amazon.com/bedrock/latest/userguide/quotas.html).

#### Known caveats

- **IAM eventual consistency.** A Bedrock role created in the same apply as the knowledge base or the
  logging setting can fail with an invalid-principal error. Re-run the apply once the role exists.
- **Guardrail versions.** Versions are immutable. Publish a new one after each change and point
  clients at it; `DRAFT` is for testing only.
- **Inference profile replacement.** Changing a profile's model, description or key replaces it, and the
  new profile has a new ARN. Clients that hold the old ARN fail until they are updated.
- **Quotas.** Guardrail count and topic, word and PII limits per account, and knowledge base count per
  Region, are not checked at plan time. See the quota page above.

## Requirements & Providers

<!-- Generated from versions.tf -->

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (hashicorp/aws) | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

```hcl
module "bedrock" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "assistant"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}
```

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

## Inputs Specification

<!-- Generated from variables.tf -->

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | First part of the rendered name. | `string` | **Required** | Yes |
| environment | dev, staging or prod. | `string` | **Required** | Yes |
| name | Second part of the rendered name; the whole name is at most 50 characters. | `string` | **Required** | Yes |
| kms_key_arn | Key ARN for the guardrail, the log group and ingestion. | `string` | **Required** | Yes |
| guardrail | Messages, content filters, PII, denied topics, blocked words, profanity filter, version. | `object({...})` | `{}` | No |
| knowledge_base | Knowledge base switch, model, role, vector store, S3 source and chunking. | `object({...})` | `{}` | No |
| inference_profiles | Application inference profiles: key to `model_arn` and `description`. | `map(object({...}))` | `{}` | No |
| invocation_logging | Logging switch, role, retention and data types. | `object({...})` | `{}` | No |
| tags | Caller tags (at most 46). | `map(string)` | `{}` | No |

## Outputs Specification

<!-- Generated from outputs.tf -->

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Guardrail ID. | No |
| arn | Guardrail ARN. | No |
| name | Rendered name. | No |
| guardrail_version | Published version, or null. | No |
| knowledge_base_id | Knowledge base ID, or null. | No |
| knowledge_base_arn | Knowledge base ARN, or null. | No |
| data_source_id | S3 data source ID, or null. | No |
| inference_profile_arns | Inference profile key to ARN. | No |
| inference_profile_invoke_arns | Inference profile key to the ARNs a caller must be allowed to invoke. | No |
| invocation_log_group_name | Log group name, or null. | No |
| invocation_log_group_arn | Log group ARN, or null. | No |
| kms_key_arn | Caller's key ARN, read back. | No |
