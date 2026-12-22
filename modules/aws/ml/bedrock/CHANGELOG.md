# Changelog: `ml/bedrock`

Releases are tagged `aws/ml/bedrock/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates a Bedrock guardrail (content filters, PII, denied topics, word lists) encrypted
  with the caller's KMS key, with an optional published version; an optional knowledge base over an
  existing OpenSearch Serverless collection with an S3 data source; and optional model invocation
  logging to an encrypted CloudWatch log group.
- `inference_profiles` creates application inference profiles, which track usage and cost for one model
  through tags. Outputs `inference_profile_arns` and `inference_profile_invoke_arns` feed the
  `model` input of `ml/bedrock-agentcore`.
- Invocation logging is account-wide: enabling it in one stack affects every model invocation in the
  account and Region.
- Recreation: changing `name`, `application` or `environment` replaces the guardrail and the
  knowledge base.
