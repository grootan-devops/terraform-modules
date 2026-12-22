# Changelog: `ml/bedrock-agentcore`

Releases are tagged `aws/ml/bedrock-agentcore/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates an AgentCore harness (a managed agent) on a Bedrock, OpenAI, Gemini or LiteLLM
  model, with its execution role, managed memory encrypted with the caller's KMS key, an optional Bedrock
  guardrail, an optional VPC placement and an optional OAuth authorizer.
- `gateway` creates an IAM-authenticated AgentCore gateway with Lambda targets and connectors to managed
  Bedrock knowledge bases, its service role, and optional CloudWatch alarms.
- `allowed_tools` never defaults to the AWS wildcard, which includes shell and file-write tools.
- Recreation: changing `application`, `environment` or `name` replaces the harness, its managed memory
  and the gateway.
- Not in this release: custom runtimes (your own container), browser, code interpreter, remote MCP
  servers, skills, inline functions, OAuth and OpenAPI gateway targets, gateway policy engines, and the
  API key credential provider itself.
