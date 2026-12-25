# AWS Bedrock AgentCore Gateway Module

Creates one gateway for AI agents: a single address behind which your agents find all their tools. A tool can be a Lambda function, an
API, an MCP server, a knowledge base, the web search of AWS, or another agent. The module also makes the role of the gateway, the saved
logins for the systems behind it, and the policies that say who may call which tool.

With only the required inputs you get an MCP gateway without tools, encrypted with your KMS key. Only AWS roles that you allow can call
it. No other account can.

### Architecture & Managed Resources

```mermaid
flowchart LR
  agent[Agent or app] -->|"signed request, or a token"| gateway[aws_bedrockagentcore_gateway.this]
  partner[Role in another account] -->|shared_with| gateway
  kms[security/kms] -->|kms_key_arn| gateway
  gateway -->|policies, policy_mode| engine["aws_bedrockagentcore_policy_engine.this, with one policy for each entry"]
  gateway -->|interceptors| check[Your Lambda functions]
  gateway --> limits["AWS::BedrockAgentCore::GatewayRateLimit"]
  gateway --> target["aws_bedrockagentcore_gateway_target.this, one for each target"]
  role["module.role[0]"] --> gateway
  secret[security/secrets-manager] -->|secret_arn| login["Saved login: API key or OAuth client"] --> target
  target --> tools["Lambda, OpenAPI, Smithy, API Gateway, MCP server, knowledge base, web search, agent runtime"]
  gateway -->|logs, traces| logs[CloudWatch and X-Ray]
  gateway -->|invoke_policy_json| caller[security/iam/role of the agent]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_bedrockagentcore_gateway.this` | Always | `application`, `environment`, `name`, `gateway_name`, `description`, `protocol`, `mcp`, `error_details`, `authorizer`, `jwt`, `interceptors`, `encryption`, `kms_key_arn` |
| `aws_bedrockagentcore_gateway_target.this["<label>"]` | One for each entry | `targets` |
| `aws_bedrockagentcore_api_key_credential_provider.this["<label>"]` | One for each entry | `api_keys` |
| `aws_bedrockagentcore_oauth2_credential_provider.this["<label>"]` | One for each entry | `oauth_clients` |
| `aws_bedrockagentcore_policy_engine.this["this"]` | With the first policy | `policies`, `policy_mode` |
| `aws_bedrockagentcore_policy.permit["<label>"]`, `.forbid["<label>"]` | One for each entry | `policies`, `policy_checks` |
| `aws_bedrockagentcore_gateway_rule.this["<label>"]` | One for each entry | `rules` |
| `aws_cloudcontrolapi_resource.rate_limit["<label>"]`, an `AWS::BedrockAgentCore::GatewayRateLimit` | One for each entry | `rate_limits` |
| `aws_bedrockagentcore_resource_policy.this[0]` | With an entry | `shared_with` |
| `module.role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | Unless you set `role` | `managed_policy_arns`, `permissions_boundary_arn` |
| `module.log_group[0]` ([`log-group`](../../../observability/cloudwatch/log-group/README.md)), `module.log_export[0]` ([`export`](../../../observability/cloudwatch/export/README.md)) | With `logs.create`; the second also with `traces` | `logs`, `traces` |
| `module.alarms` ([`alarm`](../../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |
| `terraform_data.new_gateway` | Always. Nothing in AWS. It makes a new gateway when AWS cannot change the old one | `protocol`, `mcp.tool_search` |
| `terraform_data.region` | Always. Nothing in AWS. It keeps the Region in the name of the role | - |

The gateway and its targets wait for the whole role (`depends_on`), because AWS checks the rights when it creates them. The policies wait
for the targets, because AWS checks them against the tools.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Give an agent tools | `targets`, and `invoke_policy_json` on the role of the agent |
| Give a harness this gateway | `gateways = { tools = { arn = module.tools.arn } }` in `ai/agentcore/agent` |
| Call the gateway from an app of users | `authorizer = "jwt"` with your identity provider |
| Decide who may use which tool, or with which values | `policies` |
| Check or change each request in your own code | `interceptors` |
| Protect a slow or paid system | `rate_limits` |
| One address for several agent runtimes, or a slow move to a new version | `protocol = "http"` with `rules` |
| An agent in another account | `shared_with`, see [Another account](#use-the-gateway-from-another-account) |

**Decide these before the first apply.** A later change makes a new gateway with a **new address**, and every agent must get it:
`application`, `environment`, `name`, `gateway_name`, `protocol`, `authorizer` and `mcp.tool_search`.

#### Targets

The label is the name of the target, and the first part of each tool: `orders___get_order`. Many models take only 64 characters for a
tool name, so keep labels short. Each target has exactly one of these:

| Kind | Fields | Logins (`login.type`) |
| --- | --- | --- |
| `lambda` | `arn`, and `tools` or `s3` | `role` |
| `openapi` | `schema` or `s3` | `role`, `api_key`, `oauth`, `none` |
| `smithy`, for AWS services | `schema` or `s3`, and `actions` with `resources`: what the role may do | `role`, `oauth` |
| `api_gateway`, a REST API of this account and Region with a public endpoint | `rest_api_id`, `stage`, `methods` (path to methods, `/items/*` is allowed), `tool_names` for methods without an `operationId` | `role`, `api_key`, `none` |
| `mcp_server` | `url`, `live_list`, `tool_schema` or `s3` | `role`, `api_key`, `oauth`, `none` |
| `knowledge_base`, only the type `managed` of [`ai/knowledge-base`](../../knowledge-base/README.md) | `arn`, `description`, `results`, `rerank`, `user_context`, `agentic` | `role` |
| `web_search` | `include_domains`, `exclude_domains` | `role` |
| `runtime`, only with `protocol = "http"` | `arn`, `endpoint` | `role`, `oauth`, `caller`, `token` |

- `s3` is `{ uri, bucket_owner, kms_key_arn }`. **Terraform does not see a new file under the same name.** Put a version into the name.
- `tools` of a function: name to `{ description, input_schema, output_schema }`. The schemas are JSON. AWS knows only `type`,
  `description`, `properties`, `required` and `items`. Others, such as `enum`, are refused at plan: write them into the description.
  How the function gets the name of the tool:
  [Lambda targets](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-add-target-lambda.html).
- `knowledge_base.agentic = {}` adds a second tool that searches in several steps and writes an answer. **It uses a model and costs money
  for each call.** `user_context = true` lets the app say who the user is, for documents with access rules. Your app must send it, not
  the model. AWS shows this only for the simple search; for `agentic` it is not confirmed.
- `knowledge_base.rerank = false` is needed when the knowledge base has its own `embedding` model: AWS then cannot sort the results again
  with its own model. It counts for both kinds of search.
- `web_search` costs money for each search after a free amount. You must show the sources to your users.
- `forward` passes on headers and query parameters, at most 10 of each. Pass on only what the target needs.
- `private_network` reaches an `openapi` or `mcp_server` target in your VPC, over VPC Lattice: `vpc_id`, `subnet_ids`,
  `security_group_ids`, or `resource_configuration_arn` of your own Lattice resource. AWS makes network interfaces, and you pay for
  the data. The certificate must be a public one.

#### Logins

| `login.type` | The gateway logs in with | Also set |
| --- | --- | --- |
| `role` (default) | Its own AWS role | For `openapi` and `mcp_server`: `service` (`bedrock-agentcore`, `execute-api` or `lambda`), `resource_arns`, and `region` if it is another one |
| `api_key` | A key from `api_keys` | `label`. Then `header` or `query`, and `prefix`. Without both it is `Authorization: Bearer <key>` |
| `oauth` | A token for a client of `oauth_clients` | `label`, `scopes`, `parameters`, `grant` |
| `caller` | The AWS role of the caller. The caller then needs the right on the runtime too; `invoke_policy_json` has it | `authorizer = "iam"` |
| `token` | The same token that the caller sent. AWS advises `token_exchange` instead for production | `authorizer = "jwt"` |
| `none` | Nothing. Only for servers that are open or in your VPC | |

`grant` is `client_credentials` (the gateway itself), `authorization_code` (each user agrees in the browser, with `return_url`) or
`token_exchange` (a new token for the user who called; it needs `token_exchange` in `oauth_clients` and `authorizer = "jwt"`).

**Secrets.** `api_keys` and `oauth_clients` take only the ARN of a secret in Secrets Manager. The value never goes through Terraform.

1. Create the secret with [`security/secrets-manager`](../../../security/secrets-manager/README.md).
2. Write the value by hand, as JSON: `{"api_key":"..."}` or `{"client_secret":"..."}`. Another field: `json_key`.
3. With an own key on the secret, set `kms_key_arn` in the entry, so that the role can read it.

AWS keeps tokens in the token vault of the account, encrypted with its own key. The setting for your key is in
`account-settings/bedrock`. If a secret of another account works is not confirmed: use one of this account and Region.

#### MCP servers: the list of tools is read once

AWS reads the tools of an MCP server when the target is created or changed, and keeps the list. **New tools on the server do not appear
by themselves.** Read the list again with:

```bash
aws bedrock-agentcore-control synchronize-gateway-targets --gateway-identifier <id> --target-id-list <one ID from target_ids>
```

| Other way | Good for | Not with |
| --- | --- | --- |
| `live_list = true`: AWS asks the server each time | Servers that change often | `mcp.tool_search`, `authorization_code`. If the server is down, no agent gets a list of tools |
| `tool_schema` or `s3`: your own fixed list | Servers that show tools only after the login of a user | The command above |

#### Another agent as a tool

An agent can call another agent through the gateway in two ways:

1. **A runtime with MCP.** Make the other agent with `ai/agentcore/agent`, `type = "runtime"` and protocol `mcp`. Add it as `mcp_server`
   with its address and `login = { service = "bedrock-agentcore", resource_arns = [<runtime_arn>] }`, as `reports` in the complete
   example.
2. **A Lambda function** that starts the agent and returns the answer. Use this for a harness, or for A2A and HTTP agents. AWS allows at
   most 15 minutes for a call through a gateway.

A gateway with `protocol = "http"` is something else: apps call the agents by it. It does not make tools of them.

#### Policies

A policy is a text in [Cedar](https://docs.cedarpolicy.com). Write one `permit` or `forbid` in each entry. `{gateway_arn}` in the text
becomes the ARN of this gateway. Do not use the output `arn` of the module for this.

| Part | Write |
| --- | --- |
| Who | `principal is AgentCore::IamEntity`, or `AgentCore::OAuthUser` with `jwt` |
| Only one role | `principal == AgentCore::IamEntity::"arn:aws:sts::111122223333:assumed-role/<role name>"`. **Not the ARN of the role itself**: that never fits |
| Which tool | `action == AgentCore::Action::"orders___get_order"`, or all tools of a target with `action in AgentCore::Action::"orders"`. With `protocol = "http"`: `"<target>___POST:/invocations"` |
| Where | `resource == AgentCore::Gateway::"{gateway_arn}"`. AWS wants it for a single tool or target |
| Values | `when { context.input.amount <= 100 }` |

**First look, then enforce.** With `ENFORCE` everything is blocked that no policy permits. A `forbid` always wins.

1. Apply with `policy_mode = "LOG_ONLY"`, the default. Nothing is blocked.
2. Let the agents work. See the decisions in the traces (`traces = true`) and in the metric `DenyDecisions`. The log of the gateway does
   not have them.
3. Set `policy_mode = "ENFORCE"` and apply again.

- AWS checks each policy against the gateway, so the gateway must be there first. If you start with `ENFORCE` at once, **the gateway
  blocks every call until the policies exist**, some seconds or minutes later. That is safe, but agents see errors. The same happens when
  you change `kms_key_arn`, because the policy engine is then a new one.
- When you add a `permit` and its `forbid` together, the `permit` works for a few seconds alone. Add the `forbid` first if that matters.
- To stop using policies, first apply `policy_mode = "LOG_ONLY"`, then take the policies away. Otherwise the gateway enforces an engine
  without policies for some seconds and blocks every call.
- `policy_checks = "strict"` also refuses policies that allow too much, block too much or do nothing. A `forbid` then needs a `permit`
  for the same tool.
- `terraform apply` needs `bedrock-agentcore:InvokeGateway` on the gateway. Without it the policy ends in `CREATE_FAILED`.

#### Rate limits

`by` says what to count: `target`, `tool`, `caller` (the AWS role, or `sub` in the token), `$.context.iam.sourceIdentity`, or a claim
such as `$.context.jwt.team`. In `limits`, `match` names the values. What you leave out is `*`: **each value has its own count**. Only
the last names in `by` can be left out. A request must pass all limits. Write a tool with its target: `orders___refund_order`.

**A rate limit is no security border.** If AWS cannot check it, the request goes through. A new limit also lets some more through at
first. The access is decided by `policies`.

#### Rules

Only with `protocol = "http"`. Callers use `<url>/<target>/invocations`. The rule with the lowest `priority` that fits decides which
runtime gets the request. `split = { v1 = 90, v2 = 10 }` sends one request in ten to the new version.

#### Use the gateway from another account

With `authorizer = "iam"` both sides must allow it:

| Side | What |
| --- | --- |
| Account of the gateway | `shared_with = { partner = { role_arn = "arn:aws:iam::444455556666:role/support-agent" } }`. Only exact roles. The role must exist first |
| Account of the agent | The role of the agent gets `invoke_policy_json`: `bedrock-agentcore:InvokeGateway` on the ARN of the gateway. `ai/agentcore/agent` does it by itself with `gateways = { shop = { arn = "<arn>" } }` |

- The agent signs its requests for the Region of the gateway. It needs no rights on the KMS key: the gateway uses it with its own role.
  AWS lists only the role of the gateway for the key.
- With `login.type = "caller"` the runtime must also allow the role of the other account.
- With `authorizer = "jwt"` the module refuses `shared_with`: the token decides, from any account. Give the other side a client in your
  identity provider.
- A Lambda function in another account can be a target. Its owner must allow the output `role_arn` to call it.

#### Key policy

A key of [`security/kms`](../../../security/kms/README.md) lets the IAM policies of the account decide, so the gateway and the policy
engine need no statement. Another key policy must allow:

| Who | Actions | Condition |
| --- | --- | --- |
| The role of the gateway (`role_arn`) | `kms:DescribeKey`, `kms:Decrypt`, `kms:GenerateDataKey`, `kms:CreateGrant` | `kms:ViaService` is `bedrock-agentcore.<region>.amazonaws.com`. `kms:EncryptionContext:aws:bedrock-agentcore-gateway:arn` like `arn:aws:bedrock-agentcore:<region>:<account>:gateway/<name>-*`; with `policies` also the next one, for `Decrypt` and `GenerateDataKey` |
| The role that runs Terraform | The same, and `kms:ListGrants` | The context of the gateway as above; with `policies` also `kms:EncryptionContext:aws:bedrock-agentcore-policy:policy-engine-arn` like `arn:aws:bedrock-agentcore:<region>:<account>:policy-engine/*` |
| `logs.<region>.amazonaws.com`, with `logs` | See [`log-group`](../../../observability/cloudwatch/log-group/README.md) | |
| `delivery.logs.amazonaws.com`, with `logs` | `kms:GenerateDataKey`, `kms:Decrypt` | `kms:EncryptionContext:SourceArn` like `arn:aws:logs:<region>:<account>:*` |

If the key is off or gone, the gateway and its policies cannot be read any more, and AWS denies the calls.

#### Rights of the role

For an own `role`. The trust policy allows `bedrock-agentcore.amazonaws.com`, with `aws:SourceAccount` and `aws:SourceArn` like
`arn:aws:bedrock-agentcore:<region>:<account>:gateway/<name>-*`.

| For | Actions |
| --- | --- |
| Policies | `bedrock-agentcore:GetPolicyEngine` on the engine. `AuthorizeAction` and `PartiallyAuthorizeActions` on the engine **and** the gateway |
| The key | See [Key policy](#key-policy) |
| Functions and interceptors | `lambda:InvokeFunction` |
| API Gateway | `execute-api:Invoke` on the methods |
| Runtimes | `bedrock-agentcore:InvokeAgentRuntime` on the runtime and its endpoint |
| Knowledge bases | `bedrock:GetKnowledgeBase`, `bedrock:Retrieve`; `bedrock:AgenticRetrieveStream` on `*` with `agentic` |
| Web search | `bedrock-agentcore:InvokeWebSearch` on `arn:aws:bedrock-agentcore:<region>:aws:tool/web-search.v1`, and `InvokeGateway` on the gateway |
| Logins | `bedrock-agentcore:GetWorkloadAccessToken`, `GetResourceApiKey` or `GetResourceOauth2Token`, `secretsmanager:GetSecretValue`, and `kms:Decrypt` on the key of the secret |
| Files in S3 | `s3:GetObject`, and `kms:Decrypt` on the key of the bucket |

The role of the module has exactly these, only for what you use. The right on its own policy engine is always there: added together with
the first policy, it would come too late and AWS would refuse the engine. `bedrock:AgenticRetrieveStream` needs `*`, because AWS has no
resource for it.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `shared_with`, and the IAM right there. See [Use the gateway from another account](#use-the-gateway-from-another-account) |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | AWS has no copy of a gateway. Call the module twice with the same `targets`; each has its own address |

- Agents can call a gateway in another Region.
- `web_search` exists in Tokyo, Singapore, Sydney, Frankfurt, Ireland, Northern Virginia, Ohio, Oregon and GovCloud West (2026-12-25).
  Elsewhere the plan fails.
- API Gateway, knowledge base and saved logins must be in the account and Region of the gateway.

#### Argument coverage

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_bedrockagentcore_gateway` | `name`, `description`, `tags`, `role_arn` | The name inputs, `description`, `tags`, `role` |
| | `protocol_type`, `protocol_configuration` | `protocol`, `mcp` |
| | `authorizer_type`, `authorizer_configuration` | `authorizer`, `jwt` |
| | `kms_key_arn`, `exception_level` | `encryption` and `kms_key_arn`, `error_details` |
| | `interceptor_configuration`, `policy_engine_configuration` | `interceptors`, `policies` and `policy_mode` |
| | `private_endpoint`, `private_endpoint_overrides`, `allowed_workload_configuration` in the login | Not used, see [Not covered](#not-covered) |
| `aws_bedrockagentcore_gateway_target` | `name`, `description`, `target_configuration` | The label and the kind of target |
| | `credential_provider_configuration`, `metadata_configuration`, `private_endpoint` | `login`, `forward`, `private_network` |
| | `http.passthrough`, `inference`, other values of `connector` | Not used |
| | `agentcore_runtime.schema` | Not used: AWS needs it only for guardrails in policies, which the provider cannot send |
| | `mcp_server.resource_priority` | Not used: only for servers that offer the same file address. AWS takes 1000 |
| | `connector.source.version` | Not used: AWS takes its default version for a new target and keeps it. Taking the argument away later would change nothing |
| `aws_bedrockagentcore_api_key_credential_provider` | `api_key_secret_config`, `api_key_secret_source` | `api_keys` |
| | `api_key`, `api_key_wo` | Never: the key would go through Terraform |
| `aws_bedrockagentcore_oauth2_credential_provider` | `custom_oauth2_provider_config` | `oauth_clients` |
| | `client_secret`, `client_secret_wo`, the blocks of single vendors | Not used |
| `aws_bedrockagentcore_policy_engine`, `aws_bedrockagentcore_policy` | `encryption_key_arn`, `definition`, `validation_mode` | `kms_key_arn`, `policies`, `policy_checks` |
| | `description` of a policy | Not used: write a comment with `//` in the text |
| `aws_bedrockagentcore_gateway_rule` | `priority`, `description`, `condition`, `action.route_to_target` | `rules` |
| | `action.configuration_bundle` | Not used |
| `AWS::BedrockAgentCore::GatewayRateLimit` | `DimensionKeys`, `Entries`, `Description`, `RateLimitId` | `rate_limits` and its label |
| | `Tokens` in an entry | Not used: only for models behind a gateway |
| All | `region`, `timeouts` | Not inputs: the Region of the provider, and its waiting times |

#### Not covered

| Left out | Reason |
| --- | --- |
| A gateway without login (authorizer `NONE` and `AUTHENTICATE_ONLY`) | Anybody, or any AWS account, could use your tools |
| Models behind the gateway (inference targets) and token limits | Agents call Bedrock directly. A gateway for models is another use |
| HTTP servers that are no agent runtime (passthrough), session stickiness | Use `mcp_server` or `openapi` |
| Connectors for Step Functions, AWS Marketplace and Web Answer | Rarely needed. Start a state machine from a Lambda target |
| Configuration bundles in rules | For A/B tests of prompts. The bundles are made outside this module |
| Ready vendors of OAuth, such as GitHub or Google | `discovery_url` or `endpoints` do the same for every vendor |
| Login with a signed token in place of a client secret (`PRIVATE_KEY_JWT`, `AWS_IAM_ID_TOKEN_JWT`) | Rarely needed |
| An identity provider in your VPC | Rarely needed |

#### What this module cannot set

The Terraform provider has no argument for these (checked with 6.75.0 on 2026-12-25).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Policies with guardrails or rules over time (language Dogwood) | `aws bedrock-agentcore-control create-policy --definition '{"policy":{"statement":"..."}}'` | The role then also needs `bedrock:InvokeGuardrailChecks` on `*` |
| `LOG_ONLY` for a single policy (`enforcementMode`) | `create-policy --enforcement-mode LOG_ONLY` | Good to test one new policy on a gateway that enforces |
| Own domain name in the login answers (`domainOverride`) | `aws bedrock-agentcore-control update-gateway` | Only behind an own proxy such as CloudFront. The next change of the gateway by Terraform removes it |
| AWS WAF, what it does on failure (`wafConfiguration`) | `aws bedrock-agentcore-control update-gateway` | The next change of the gateway by Terraform removes it |
| Skip MCP servers that are down (`listingFailureMode`), no pages in the list of tools | `aws bedrock-agentcore-control update-gateway` | The next change of the gateway by Terraform removes it |
| Private certificate authority of a target | `aws bedrock-agentcore-control update-gateway-target` | Use a public certificate |
| Workload identity of IAM, `JWT_SVID` logins | Preview | Wait until it is final |

#### What Terraform does not show

- **Changes by hand to a rate limit.** Cloud Control does not compare them with your code.
- New tools on an MCP server, and a new file under the same S3 name.
- That a user has not agreed yet with `authorization_code`: the target then waits in `CREATE_PENDING_AUTH`, and Terraform goes on.

### Security & Compliance Guardrails

- **The address is on the internet, but nobody gets in without a login.** For private traffic add a VPC endpoint with
  [`network/vpc-endpoint`](../../../network/vpc-endpoint/README.md).
- **Every caller can use all rights of the gateway role.** Use `policies`, or separate gateways, when callers may not do the same things.
- A token needs at least one of audience, client, scope or claim. Otherwise every token of the identity provider would open the gateway.
- No secret goes into the state, also not marked as sensitive. The client ID of OAuth does; it is not a secret.
- `error_details` is off, so that callers do not see how the gateway is built.
- `pass_headers` gives your function the token of the caller. Do not write it into a log.
- The key is checked before anything is created: enabled, yours, symmetric, and in the same account and Region.

#### Personal data

| What | Where | How long | Key |
| --- | --- | --- | --- |
| Questions and answers of tools | Only in the log, if `logs.create` is on | `retention_in_days`, 3 by default | Yours |
| Tool names, times and errors | The traces in `aws/spans`, if `traces` is on | The setting of that log group in the account | That of the log group |
| Tokens of users | Token vault of the account | Managed by AWS | `account-settings/bedrock` |

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for a gateway |
| Backup and recovery | Nothing to back up: a gateway holds only settings, and Terraform has them. A new gateway has a new address |
| KMS encryption | Your key by default for the gateway, the policies and the log, `aws_key` as a choice. No `off`: AWS always encrypts |
| Encryption in transit | Only HTTPS, on both sides |
| Logs | `logs` and `traces`, off by default. The log keeps 3 days, with your key |
| Alarms and alerts | `alarms`, off by default. AWS documents no events for a gateway, so there are no `alerts` |
| IAM | One role with the rights of the targets. `role`, `managed_policy_arns` and `permissions_boundary_arn` change it |
| Public access | Never without a login. No other account by default |
| High availability | A Regional service, managed by AWS |
| Secrets | Only ARNs of your secrets |
| Cost | You pay for calls, also for tool lists. Extra: `mcp.tool_search` for each tool and search, `web_search`, `agentic`, the policy checks, logs and traces. No fixed price. See [prices](https://aws.amazon.com/bedrock/agentcore/pricing/) |

#### Alarms

Off by default. With `create = true` the first two exist.

| Key | Fires when | Default |
| --- | --- | --- |
| `system_errors` | Requests failed inside AWS or at a target | More than 0 in 5 minutes |
| `throttled` | Requests were over a limit | More than 0 in 5 minutes |
| `user_errors` | Requests were refused as wrong or not allowed | Only with a value in `thresholds` |
| `latency` | Average milliseconds until the answer starts, for 15 minutes | Only with a value in `thresholds` |
| `denied` | Calls that no policy permits, also in `LOG_ONLY`. Needs `policies` | Only with a value in `thresholds` |

AWS does not say which dimensions come together, so the alarms ask with Metrics Insights for the ARN of the gateway or the ID of the
policy engine. AWS shows the ARN in an example. The ID of the policy engine is not confirmed, and also not if `denied` counts tools that
a policy only hides from a list: look at this alarm once after the first calls.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-25 AgentCore was on none of
the AWS lists of services that end, and no argument in use was deprecated.

The role that runs Terraform needs the `bedrock-agentcore:` actions for gateways, targets, rules, policies and credential providers, and:

- `iam:PassRole` for the role of the gateway, and `bedrock-agentcore:CreateWorkloadIdentity`, `GetWorkloadIdentity` and
  `DeleteWorkloadIdentity`: AWS makes one for each gateway.
- With your own key the rights in [Key policy](#key-policy), for each gateway, not only with `policies`.
- `bedrock-agentcore:SynchronizeGatewayTargets` for each target.
- For `api_keys` and `oauth_clients` `bedrock-agentcore:CreateTokenVault`, and `secretsmanager:GetSecretValue` and `DescribeSecret` on your
  secrets.
- For an `mcp_server` with a login `bedrock-agentcore:GetWorkloadAccessToken`, `GetWorkloadAccessTokenForUserId`, `GetResourceOauth2Token` and
  `GetResourceApiKey`.
- For `api_gateway` `apigateway:GET` on `arn:aws:apigateway:<region>::/restapis/<api>/stages/<stage>/exports/*`. AWS reads the API with the
  rights of the role that runs Terraform.
- `bedrock-agentcore:InvokeGateway`, `ManageResourceScopedPolicy` and `ManageAdminPolicy` with `policies`.
- `cloudformation:DescribeType`, `CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`, `GetResourceRequestStatus` and the
  actions with `GatewayRateLimit` for `rate_limits`.
- `bedrock-agentcore:AllowVendedLogDeliveryForResource` with `logs` and `traces`.
- With `private_network` `iam:CreateServiceLinkedRole` for `bedrock-agentcore.amazonaws.com`, `ec2:CreateNetworkInterface`,
  `ec2:DescribeVpcs`, `ec2:DescribeSubnets` and `ec2:DescribeSecurityGroups`. With `resource_configuration_arn` also
  `vpc-lattice:GetResourceConfiguration`, `CreateServiceNetworkResourceAssociation`, `GetServiceNetworkResourceAssociation`,
  `ListServiceNetworkResourceAssociations` and `AssociateViaAWSService`.

`traces` needs CloudWatch Transaction Search in the account: `transaction_search` in
[`account-settings/cloudwatch`](../../../account-settings/cloudwatch/README.md).

## Usage Examples

### Minimal Working Example

```hcl
module "tools" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/gateway?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "tools"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  targets = {
    orders = {
      lambda = {
        arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-orders"
        tools = {
          list_orders = { description = "Lists the open orders of the shop." }
        }
      }
    }
  }
}
```

### Complete Production Example

1. `tools` is an MCP gateway with every kind of target, both kinds of saved login, two policies in `LOG_ONLY`, limits, interceptors, a
   log, traces and alarms.
2. `support_agent_role` and `partner_agent_role` may call it, from this and from another account.
3. `agents` is a second gateway with `protocol = "http"`. Users log in with a token, and one request in ten goes to the new agent.

The functions, APIs, knowledge base, runtimes, files, network and the two policies must exist. All IDs are placeholders. Before the first
apply create the two secrets with `-target` and write their values by hand. AWS takes only a role that exists, and here the role of the
partner needs the gateway: leave `shared_with` out in the first apply, and add it in the second.

These cannot be combined: `runtime`, `rules` with `protocol = "mcp"`; `mcp` and all other targets with `http`; `shared_with`, `caller`
and `principals` with `jwt`; `jwt`, `token` and `token_exchange` with `iam`; `role` with `managed_policy_arns` or
`permissions_boundary_arn`; `live_list` with `tool_search`.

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
  region = local.region
}

provider "aws" {
  alias  = "partner"
  region = local.region

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id   = "111122223333"
  region       = "us-east-1"
  topic_arn    = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-agent-alarms"
  partner_role = "arn:aws:iam::444455556666:role/partner-prod-support-agent"
  agent_arn    = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:runtime/reports-AbCdEfGhIj"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "agents"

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

    log-delivery = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] },
      ]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "agent-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "parts_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "parts-api-key"
  description = "JSON with the field api_key. Write the value by hand."
  kms_key_arn = module.kms.arn
}

module "crm_client" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "crm-client"
  description = "JSON with the field client_secret. Write the value by hand."
  kms_key_arn = module.kms.arn
}

module "tools" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/gateway?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "tools"
  description   = "Tools for the agents of the shop"
  tags          = { Team = "agents" }
  kms_key_arn   = module.kms.arn
  error_details = false

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/shop-prod-agent-tools"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/workload-boundary"

  mcp = {
    instructions            = "Look into the handbook first. Search the web only for prices of other shops."
    tool_search             = true
    versions                = ["2025-06-18", "2025-11-25"]
    streaming               = true
    session_timeout_seconds = 3600
  }

  api_keys = {
    parts = { secret_arn = module.parts_key.arn, json_key = "api_key", kms_key_arn = module.kms.arn }
  }

  oauth_clients = {
    crm = {
      client_id     = "shop-gateway"
      secret_arn    = module.crm_client.arn
      kms_key_arn   = module.kms.arn
      discovery_url = "https://login.example.com/.well-known/openid-configuration"
    }
  }

  targets = {
    orders = {
      description = "Orders of the shop"

      lambda = {
        arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-orders"

        tools = {
          get_order = {
            description = "Gets one order with its lines."
            input_schema = jsonencode({
              type       = "object"
              properties = { order_id = { type = "string", description = "Number of the order, such as 1042" } }
              required   = ["order_id"]
            })
          }

          refund_order = {
            description = "Pays money back for an order."
            input_schema = jsonencode({
              type = "object"
              properties = {
                order_id = { type = "string", description = "Number of the order" }
                amount   = { type = "integer", description = "Whole euros" }
              }
              required = ["order_id", "amount"]
            })
          }
        }
      }
    }

    parts = {
      description = "Parts of the supplier, over his API"
      openapi     = { s3 = { uri = "s3://shop-prod-schemas/parts.json", bucket_owner = local.account_id, kms_key_arn = module.kms.arn } }
      login       = { type = "api_key", label = "parts", header = "x-api-key" }
      forward     = { request_headers = ["x-correlation-id"] }
    }

    crm = {
      description = "Customers, from the MCP server of the CRM"
      mcp_server  = { url = "https://crm.example.com/mcp" }
      login       = { type = "oauth", label = "crm", scopes = ["customers/read"] }
    }

    reports = {
      description = "The reports agent, an MCP server on AgentCore Runtime"
      mcp_server  = { url = "https://bedrock-agentcore.${local.region}.amazonaws.com/runtimes/${urlencode(local.agent_arn)}/invocations?qualifier=DEFAULT" }
      login       = { service = "bedrock-agentcore", resource_arns = [local.agent_arn] }
    }

    warehouse = {
      description = "Server in the VPC"
      mcp_server  = { url = "https://warehouse.internal.example.com/mcp" }
      login       = { type = "none" }

      private_network = {
        vpc_id             = "vpc-0a1b2c3d4e5f60001"
        subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
        security_group_ids = ["sg-0a1b2c3d4e5f60001"]
      }
    }

    stock = {
      description = "Stock, from API Gateway"

      api_gateway = {
        rest_api_id = "a1b2c3d4e5"
        stage       = "prod"
        methods     = { "/items/{id}" = ["GET"] }
        tool_names  = { get_item = { path = "/items/{id}", method = "GET", description = "Gets the stock of one item." } }
      }
    }

    carts = {
      description = "Open carts in DynamoDB"

      smithy = {
        s3        = { uri = "s3://shop-prod-schemas/dynamodb.json", kms_key_arn = module.kms.arn }
        actions   = ["dynamodb:GetItem"]
        resources = ["arn:aws:dynamodb:${local.region}:${local.account_id}:table/shop-prod-carts"]
      }
    }

    handbook = {
      knowledge_base = {
        arn         = "arn:aws:bedrock:${local.region}:${local.account_id}:knowledge-base/ABCDEFGHIJ"
        description = "Handbook and rules of the shop"
        results     = 5
        agentic     = { max_steps = 3 }
      }
    }

    web = {
      web_search = { exclude_domains = ["example.net"] }
    }
  }

  policy_mode   = "LOG_ONLY"
  policy_checks = "schema"

  policies = {
    read_everything = <<-EOT
      permit(
        principal is AgentCore::IamEntity,
        action in [
          AgentCore::Action::"orders",
          AgentCore::Action::"parts",
          AgentCore::Action::"crm",
          AgentCore::Action::"handbook",
          AgentCore::Action::"web"
        ],
        resource == AgentCore::Gateway::"{gateway_arn}"
      );
    EOT

    no_large_refunds = <<-EOT
      forbid(
        principal,
        action == AgentCore::Action::"orders___refund_order",
        resource == AgentCore::Gateway::"{gateway_arn}"
      )
      when { context.input.amount > 100 };
    EOT
  }

  interceptors = {
    request  = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-check-request", pass_headers = true }
    response = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-hide-names" }
  }

  rate_limits = {
    per-target = {
      description = "Protects the systems behind the tools"
      by          = ["target"]
      limits = [
        { match = { target = "crm" }, requests_per_second = 5, connections = 10 },
        { requests_per_second = 50 },
      ]
    }

    per-caller = {
      by     = ["caller", "tool"]
      limits = [{ requests_per_minute = 120 }]
    }
  }

  shared_with = {
    partner = { role_arn = local.partner_role }
  }

  logs   = { create = true, retention_in_days = 7 }
  traces = true

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["throttled"]
    thresholds    = { user_errors = 50, latency = 5000, denied = 10 }
  }
}

module "support_agent_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "support-agent"
  trusted_services = ["bedrock-agentcore.amazonaws.com"]
  trust_conditions = { "bedrock-agentcore.amazonaws.com" = { source_accounts = [local.account_id] } }
  inline_policies  = { call-tools = { json = module.tools.invoke_policy_json } }
}

module "partner_agent_role" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  providers = { aws = aws.partner }

  application      = "partner"
  environment      = "prod"
  name             = "support-agent"
  trusted_services = ["bedrock-agentcore.amazonaws.com"]
  trust_conditions = { "bedrock-agentcore.amazonaws.com" = { source_accounts = ["444455556666"] } }
  inline_policies  = { call-tools = { json = module.tools.invoke_policy_json } }
}

module "agents_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "agents-gateway"
  trusted_services = ["bedrock-agentcore.amazonaws.com"]
  trust_conditions = {
    "bedrock-agentcore.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:gateway/shop-prod-agents-*"]
    }
  }

  inline_policies = {
    call-agents = {
      statements = {
        CallAgents = {
          actions   = ["bedrock-agentcore:InvokeAgentRuntime"]
          resources = [for name in ["support_v1-AbCdEfGhIj", "support_v2-AbCdEfGhIj"] : "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:runtime/${name}*"]
        }
      }
    }
  }
}

module "agents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/gateway?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "agents-for-the-customers-of-the-shop"
  gateway_name = "shop-prod-agents"
  description  = "One address for the support agents"
  protocol     = "http"
  encryption   = "aws_key"
  role         = { arn = module.agents_role.arn }

  authorizer = "jwt"
  jwt = {
    discovery_url = "https://login.example.com/.well-known/openid-configuration"
    audiences     = ["shop-agents"]
    clients       = ["shop-app"]
    scopes        = ["agents/use"]
    claims        = { groups = { any_of = ["customers", "staff"] } }
  }

  targets = {
    support-v1 = { runtime = { arn = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:runtime/support_v1-AbCdEfGhIj" } }
    support-v2 = { runtime = { arn = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:runtime/support_v2-AbCdEfGhIj", endpoint = "DEFAULT" } }
  }

  rules = {
    try-v2 = {
      priority    = 100
      description = "One request in ten goes to the new version"
      paths       = ["support-v1"]
      split       = { support-v1 = 90, support-v2 = 10 }
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-`, a letter first. **A change makes a new gateway** | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. **A change makes a new gateway** | `string` | `**Required**` | Yes |
| `name` | Last part of the name. The module takes at most 48 characters for all three together. **A change makes a new gateway** | `string` | `**Required**` | Yes |
| `gateway_name` | Own name, when the normal one is too long. **A change makes a new gateway** | `string` | `null` | No |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `description` | What the gateway is for, at most 200 characters | `string` | `null` | No |
| `protocol` | `mcp` for tools, `http` for agent runtimes. **A change makes a new gateway** | `string` | `"mcp"` | No |
| `mcp` | `{ instructions, tool_search = false, versions, streaming = false, session_timeout_seconds }`. `tool_search` lets agents find tools with words; it costs extra, and **a change makes a new gateway**. `versions` are `2025-03-26`, `2025-06-18` and `2025-11-25`; `2026-07-28` can be added. Some accounts cannot change them later | `object({...})` | `{}` | No |
| `error_details` | Send the reason of an error to the caller | `bool` | `false` | No |
| `authorizer` | `iam` or `jwt`. **A change makes a new gateway** | `string` | `"iam"` | No |
| `jwt` | `{ discovery_url, audiences, clients, scopes, claims }`. `claims` is a name to `{ value }`, or `{ any_of }` for a claim that is a list | `object({...})` | `null` | No |
| `targets` | Label to the target, its `login`, `forward` and `private_network`. See [Targets](#targets) and [Logins](#logins) | `map(object({...}))` | `{}` | No |
| `api_keys` | Label to `{ secret_arn, json_key = "api_key", kms_key_arn }` | `map(object({...}))` | `{}` | No |
| `oauth_clients` | Label to `{ client_id, secret_arn, json_key = "client_secret", kms_key_arn, discovery_url }`. In place of `discovery_url`: `endpoints = { issuer, authorization, token }`. `token_exchange = { grant = "TOKEN_EXCHANGE", actor_token = "NONE", actor_scopes }` | `map(object({...}))` | `{}` | No |
| `policies` | Name to Cedar text, see [Policies](#policies) | `map(string)` | `{}` | No |
| `policy_mode` | `LOG_ONLY` or `ENFORCE` | `string` | `"LOG_ONLY"` | No |
| `policy_checks` | `schema` or `strict` | `string` | `"schema"` | No |
| `rules` | Label to `{ priority, description, paths, principals, target }`, or `split` in place of `target`. See [Rules](#rules) | `map(object({...}))` | `{}` | No |
| `rate_limits` | Label to `{ description, by, limits = [{ match, requests_per_second, requests_per_minute, connections }] }`. See [Rate limits](#rate-limits) | `map(object({...}))` | `{}` | No |
| `interceptors` | `{ request, response }`, each `{ function_arn, pass_headers = false }` | `object({...})` | `{}` | No |
| `shared_with` | Label to `{ role_arn }` of another account | `map(object({...}))` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the gateway, the policies and the log | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `role` | `{ arn }` of your own role, see [Rights of the role](#rights-of-the-role) | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Policy that limits the role of the module | `string` | `null` | No |
| `logs` | `{ create = false, retention_in_days = 3 }`. **The log has questions and answers** | `object({...})` | `{}` | No |
| `traces` | Send the steps of each request to X-Ray | `bool` | `false` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the gateway | No |
| `arn` | ARN of the gateway, for `gateways` of `ai/agentcore/agent` | No |
| `url` | Address of the gateway, for the settings of your agent. With `http` add `/<target>/invocations` | No |
| `role_arn` | Role of the gateway, for the policy of a function, secret, bucket or key in another account | No |
| `invoke_policy_json` | Right to call the gateway. For `inline_policies` of `security/iam/role`. `null` with `jwt` | No |
| `target_ids` | Label to the ID of the target, to read the tools of an MCP server again | No |
| `api_key_provider_arns` | Label to the saved login, for `ai/agentcore/agent` | No |
| `oauth_provider_arns` | Label to the saved login, for `ai/agentcore/agent` | No |
| `policy_engine_arn` | ARN of the policy engine. `null` without policies | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, `gateway_name`, `authorizer`, `protocol`, `mcp.tool_search` | **A new gateway with a new address.** The old one is deleted first, so all calls fail until the new one is there and the agents know its address. `shared_with`, targets, rules, rate limits and policies are made again |
| The label of a target, or another kind of target | A new target. Its tools have a new name, or are gone for a moment |
| Everything else in `targets` | In place. An MCP server is asked for its tools again |
| The label in `api_keys` or `oauth_clients` | The new login is made first, then the target changes, then the old one goes |
| `secret_arn`, or a new value in the secret | In place. Terraform does not see a new value. When AWS uses it is not confirmed: test after a change |
| `encryption`, `kms_key_arn` | The gateway changes in place. **The policy engine is a new one**, see [Policies](#policies). The role loses the right on the old key before the gateway changes. If AWS then still can read the gateway is not confirmed: give the role `kms:Decrypt` on the old key with `managed_policy_arns` during the change |
| `by` of a rate limit | A new limit. For a moment there is none |
| Only the label of a rate limit | Terraform makes the new limit while it deletes the old one, and AWS allows only one with the same `by`. Apply again if AWS reports a conflict |
| Two rules swap their `priority` | Not in one step: AWS allows each number once. Give one of them a free number first |
| Taking a target away that a policy or rule names | Take it out of `policies` and `rules` first, in an apply of its own. AWS may refuse it otherwise |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `Insufficient permissions to call gateway` for a policy | The role that runs Terraform has no `bedrock-agentcore:InvokeGateway` | Allow it |
| Policy `CREATE_FAILED`, action not defined | The tool name is wrong, or the MCP server did not show the tool | Compare with the list of tools of the gateway |
| Conflict or throttling with many targets | AWS works on at most 5 targets of a gateway at a time | `terraform apply -parallelism=5` |
| Target `FAILED` | AWS cannot reach the server, or the login is wrong | Read the reason with `aws bedrock-agentcore-control get-gateway-target` |
| Access denied right after the first apply | IAM needs some seconds for a new role | Apply again |
| `Policy evaluation failed`, all calls blocked | An own `role` has no rights on the policy engine | See [Rights of the role](#rights-of-the-role) |
| No tool list for any agent | A server with `live_list` is down | Take it out, or use the stored list |

#### Quotas

For each gateway: 100 targets, 1,000 tools for each target, 20 rules, 50 rate limits, 15 minutes for a call. For each account and Region:
1,000 gateways, 50 API keys and 50 OAuth clients. A schema has at most 1 MB in the code and 10 MB in S3, a policy 10 KB. The inline
policy of a role has at most 10,240 characters: with very many targets use an own `role`. See
[the quotas](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/bedrock-agentcore-limits.html).

#### Sandbox test

`tests/sandbox` creates a gateway with the key of AWS, then one with your key, a web search, an API with a saved key, an OAuth client, a
policy, a rate limit, sharing, a log and alarms. It then enforces another policy and takes away the rest. A third gateway is replaced
together with its rate limit. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`. A helper makes a KMS key, two secrets with a value that opens nothing, and a role.
- The KMS key stays in "Pending deletion" for 7 days.
- It calls no tool. It does not test functions, MCP servers, knowledge bases, runtimes, `jwt`, `traces` or another account.

## AWS References

- Gateway: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway.html
- Targets: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-supported-targets.html
- MCP servers and their tools: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-target-MCPservers.html
- Agent runtimes: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-target-http-runtime.html
- Login of callers: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-inbound-auth.html
- Login at targets: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-outbound-auth.html
- Rights: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-prerequisites-permissions.html
- Policies: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/policy.html
- Rate limits: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-rate-limits.html
- Rules: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-rules.html
- Interceptors: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-interceptors.html
- Other accounts: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/resource-based-policies.html
- Encryption: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-encryption.html
- Encryption of policies: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/policy-encryption.html
- Private servers: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-vpc-egress.html
- Metrics and logs: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/observability-gateway-metrics.html
