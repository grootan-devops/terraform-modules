# AWS Bedrock AgentCore Module

Creates an Amazon Bedrock AgentCore harness: an agent that AWS runs for you from a model, a system prompt
and a list of tools, without agent code or a container. The module adds the execution role, encrypted
memory, an optional guardrail and an optional gateway that gives the agent Lambda and knowledge base tools.

Models, guardrails, knowledge bases and inference profiles are Amazon Bedrock resources. Create them with
[`ml/bedrock`](../bedrock/README.md) and connect them here:

| From `ml/bedrock` | To this module |
| --- | --- |
| `inference_profile_arns["chat"]` | `model.id` |
| `inference_profile_invoke_arns["chat"]` | `model.invoke_arns` |
| `arn`, `guardrail_version`, `kms_key_arn` | `guardrail.arn`, `guardrail.version`, `guardrail.kms_key_arn` |
| `knowledge_base_id`, `knowledge_base_arn` | a Lambda function in `gateway.lambda_targets` |

### Architecture & Managed Resources

```text
 caller ── InvokeHarness (IAM or OAuth) ──► harness ──► model (Bedrock + guardrail, or outside provider)
                                              │  └────► memory (CMK)
                                              └ SigV4 ► gateway (CMK) ──► Lambda ──► vector knowledge base
                                                                     └──► managed knowledge base
```

| Resource | Switch | Purpose |
| --- | --- | --- |
| `aws_bedrockagentcore_harness` | always | The agent |
| `aws_iam_role`, `aws_iam_role_policy` (`harness`) | always | Execution role of the agent |
| `aws_bedrockagentcore_gateway` | `gateway.create` | MCP endpoint for the agent's tools |
| `aws_bedrockagentcore_gateway_target` (`lambda`) | one per `gateway.lambda_targets` key | Lambda tools |
| `aws_bedrockagentcore_gateway_target` (`knowledge_base`) | one per `gateway.knowledge_bases` key | Managed knowledge base tools |
| `aws_iam_role`, `aws_iam_role_policy` (`gateway`) | `gateway.create` | Service role of the gateway |
| Alarms (`observability/cloudwatch/alarm`) | `alarms.create` | Gateway alarms |

- Created by AWS with the harness, not by Terraform: an AgentCore runtime (`runtime_arn`), the managed
  memory (`memory_arn`), a workload identity and the runtime log group.
- Referenced: the KMS key, the model, guardrail, Lambda functions, knowledge bases, subnets, security
  groups, the API key credential provider and the alarm topic.
- Names: the gateway is `<application>-<environment>-<name>`, hash-truncated to 40 characters. The harness
  has the same name with underscores, because AWS allows no hyphens in it.
- Region: check that AgentCore, the model and the guardrail are all available in the stack's Region.
- HA: AgentCore is a regional, AWS-managed service. In a VPC, pass subnets in at least two zones.
- Backup: none. The agent is configuration. Managed memory has no export here and is deleted with the
  harness; use `memory.mode = "existing"` for memory that must outlive it.

#### Models

| `model.provider` | Needs | Access |
| --- | --- | --- |
| `bedrock` (default) | `id`, `invoke_arns` | The agent's role |
| `openai`, `gemini` | `id`, `api_key_arn` | API key in AgentCore Identity |
| `litellm` | `id`; `api_key_arn` and `api_base` when the provider needs them | API key, or the role for `bedrock/` ids |

For an outside provider, store the key in an AgentCore Identity API key credential provider first, outside
this module, and pass its ARN. The key never enters the plan or state of this module.

#### Knowledge bases

There are two routes, depending on the type of the knowledge base:

- **Vector knowledge base** (what `ml/bedrock` creates): a Lambda function calls `bedrock:Retrieve`, and
  `gateway.lambda_targets` exposes it as a tool.
  [examples/complete](examples/complete/main.tf) includes the
  [function code](examples/complete/src/query_knowledge_base.py).
- **Managed knowledge base** (type `MANAGED`): list it in `gateway.knowledge_bases`. No function is needed.
  The module cannot check the type at plan time.

#### Alarms

Namespace `AWS/Bedrock-AgentCore`, dimension `Resource` (the gateway ARN), one 5-minute period:

| Key | Metric | Default threshold |
| --- | --- | --- |
| `system_errors` | `SystemErrors` (Sum) | 5 |
| `throttles` | `Throttles` (Sum) | 1 |
| `user_errors` | `UserErrors` (Sum) | off until set |
| `latency` | `Latency` (Average, milliseconds) | off until set |

### Security & Compliance Guardrails

- **Tools.** AWS gives an agent without a tool list its whole recommended set, including `shell` and file
  writes. This module always sends a list. The default is `todo_write` only, plus the gateway's tools when
  there is a gateway. Set `allowed_tools` to narrow it, for example `["@gateway/handbook___search"]`.
  `"*"` is accepted but opens everything, including tools AWS adds later.
- **`allowed_tools` does not cover direct commands.** `bedrock-agentcore:InvokeAgentRuntimeCommand` runs
  commands in the agent's environment without the model. Do not grant it to callers;
  `invoke_policy_json` leaves it out.
- **Encryption.** `kms_key_arn` is required and checked inline (enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account, partition and Region). It encrypts the managed
  memory and the gateway. Without this setting AWS would use a key it owns.
- **Guardrail.** The harness has no guardrail argument, so the module sends `guardrailConfig` with each
  Converse request. It is rejected with other providers and API formats, where it would be ignored.
- **Callers** authenticate with IAM (attach `invoke_policy_json`) or, with `jwt_authorizer`, an OAuth token.
  The gateway accepts IAM only.
- **IAM.** `permissions_boundary_arn` applies to both roles. The agent's role follows the AWS sample policy,
  narrowed to the configured models, guardrail, key, memory and gateway. These statements keep a `*`
  resource because the action has no narrower scope or AWS documents it that way: X-Ray tracing,
  `logs:PutResourcePolicy`, `cloudwatch:PutMetricData` (limited to the `bedrock-agentcore` namespace), image
  registry tokens, `bedrock-mantle:CallWithBearerToken`, and `bedrock:AgenticRetrieveStream` on the gateway
  role.
- **Prompts.** `system_prompt` is stored in plan and state. Put no secrets in it.
- Key policy statements for the caller's `security/kms` key, all with `kms:ViaService` =
  `bedrock-agentcore.<region>.amazonaws.com`:

| Principal | Actions |
| --- | --- |
| The role that runs Terraform (managed memory) | `kms:CreateGrant`, `kms:Decrypt`, `kms:DescribeKey`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:ReEncrypt*` |
| The gateway role (`gateway_role_arn`) | `kms:DescribeKey`, `kms:Decrypt`, `kms:GenerateDataKey`, `kms:CreateGrant` |

  The module also puts the gateway statements in the gateway role's own policy, which is enough when the
  key policy delegates to IAM. The agent's role also needs `kms:Decrypt` on `guardrail.kms_key_arn`; the
  module adds it to the role, and the key policy must allow it.
- Sources: [harness security](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/harness-security.html),
  [harness tools](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/harness-tools.html),
  [Lambda targets](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-add-target-lambda.html),
  [guardrail keys](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-permissions-kms.html).

#### Known caveats

- **Not yet applied to an AWS account.** The module is checked with mock providers only. Confirm these in a
  sandbox first: an application inference profile ARN as `model.id`, the guardrail through
  `guardrailConfig`, and the managed knowledge base connector.
- **Runtime logs.** AWS creates the log group `/aws/bedrock-agentcore/runtimes/<runtime id>` itself, without
  your KMS key or a retention period. Set both on it after the first apply. It can hold prompts.
- **Memory key.** AWS cannot change the key of a managed memory after creation. Plan a new key as a
  replacement of the harness, which loses its memory.
- **VPC mode.** The VPC needs endpoints for `ecr.dkr`, `ecr.api`, `s3`, `bedrock-runtime` and the gateway
  (or a NAT gateway). Outside providers always need internet access.
- **IAM eventual consistency.** The first apply can fail because a new role is not visible yet. Run it again.
- **Quotas.** AgentCore quotas are not checked at plan time.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (hashicorp/aws) | >= 6.75.0 |

Child module: `observability/cloudwatch/alarm` (same release).

## Usage Examples

### Minimal Working Example

```hcl
module "agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ml/bedrock-agentcore?ref=<version>"

  application   = "shop"
  environment   = "dev"
  name          = "assistant"
  kms_key_arn   = module.kms.arn
  system_prompt = "You are a helpful shop assistant."

  model = {
    id          = "amazon.nova-pro-v1:0"
    invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
  }
}
```

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf): an agent with an inference profile, a
guardrail, a knowledge base tool, a VPC and alarms, and a second agent on OpenAI.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | First part of the rendered name. | `string` | **Required** | Yes |
| environment | dev, staging or prod. | `string` | **Required** | Yes |
| name | Last part of the rendered name. | `string` | **Required** | Yes |
| kms_key_arn | Customer managed key ARN for the managed memory and the gateway. | `string` | **Required** | Yes |
| model | Provider, model ID, access and inference settings. | `object({...})` | **Required** | Yes |
| system_prompt | System prompt of the agent. | `string` | **Required** | Yes |
| guardrail | Guardrail ARN, version, key and trace. | `object({...})` | `null` | No |
| allowed_tools | Tools the agent may use. | `list(string)` | `["todo_write"]` | No |
| gateway | Gateway switch, Lambda targets and managed knowledge bases. | `object({...})` | `{}` | No |
| memory | `managed`, `existing` or `disabled`; ARN; event expiry (3 to 365 days, AWS default 30). | `object({...})` | `{}` | No |
| network | Subnets and security groups for VPC mode; null for public mode. | `object({...})` | `null` | No |
| jwt_authorizer | OAuth authorizer for callers; null for IAM. | `object({...})` | `null` | No |
| limits | Iterations, output tokens and seconds for one invocation. | `object({...})` | `{}` | No |
| alarms | Alarm switch, topic, disabled keys and thresholds. | `object({...})` | `{}` | No |
| permissions_boundary_arn | Permissions boundary of both roles. | `string` | `null` | No |
| tags | Caller tags (at most 46). | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| id, arn, name | Harness ID, ARN and name. | No |
| role_arn, role_name | Execution role of the agent. | No |
| runtime_arn | Runtime AWS creates for the harness. | No |
| memory_arn | Managed or existing memory, or null. | No |
| allowed_tools | Tools the agent may use, as sent to AWS. | No |
| invoke_policy_json | IAM policy for callers, or null with `jwt_authorizer`. | No |
| gateway_id, gateway_arn, gateway_role_arn | Gateway and its role, or null. | No |
| endpoint | MCP URL of the gateway, or null. | No |
| alarm_arns | Alarm key to ARN. | No |
| kms_key_arn | Caller's key ARN, read back. | No |
