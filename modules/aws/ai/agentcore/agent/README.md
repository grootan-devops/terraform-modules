# AWS Bedrock AgentCore Agent Module

One AI agent on Amazon Bedrock AgentCore, with its role and everything that it uses: memory, tools, a gateway, a browser, a code interpreter, scores and fixed
addresses. Two kinds:

- **`harness`** (default): AWS runs the agent. You give a model, a prompt and tools, and write no code.
- **`runtime`**: your own code runs, as an image or a zip with Python.

With only the required inputs you get a harness that talks to one Bedrock model, over the network of AWS. Only roles with a policy for it may call it. It remembers
nothing, may use no tool except a to-do list, and costs nothing while nobody calls it.

> **Whoever may call the agent can use everything that the agent can use.** A caller of a harness can also send an own prompt, model and tools with a call, and they run
> with the role of the agent. Give this right only to your own apps, never to the browser of a user, and let the app pass on only the question.
>
> **You pay for each call:** the model, and the time that a session is open. Long-term memory, scores and a guardrail call models too. See [Cost](#cost).

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[Your app] -->|invoke_policy_json| agent["aws_bedrockagentcore_harness.this or aws_bedrockagentcore_agent_runtime.this"]
  other[shared_with] -->|"caller_role_arn or policy"| agent
  role[module.role] --> agent
  model["ai/bedrock: model, guardrail"] -->|model, guardrail| agent
  agent --> memory[aws_bedrockagentcore_memory.this]
  agent -->|gateway| gateway["module.gateway (ai/agentcore/gateway)"]
  agent -->|gateways| shared[Gateways that exist]
  agent -->|mcp_servers| mcp[MCP servers]
  secret[security/secrets-manager] -->|api_keys| keys[aws_bedrockagentcore_api_key_credential_provider.this] --> agent
  agent --> browser[aws_bedrockagentcore_browser.this]
  agent --> code[aws_bedrockagentcore_code_interpreter.this]
  key[security/kms] -->|kms_key_arn| memory
  agent -->|traces| scores[aws_bedrockagentcore_online_evaluation_config.this]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_bedrockagentcore_harness.this[0]` | By default | `type = "harness"` |
| `aws_bedrockagentcore_agent_runtime.this[0]` | In its place | `type = "runtime"` |
| `module.role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)), `terraform_data.region` | By default | `role`, and each part that needs a right |
| `terraform_data.new_agent` | Always. It remembers the kind of login, because another one needs a new agent. Nothing in AWS | `jwt` |
| `aws_bedrockagentcore_memory.this[0]`, `aws_bedrockagentcore_memory_strategy.this`, `module.memory_role[0]` | Off | `memory` |
| `module.gateway[0]` ([`ai/agentcore/gateway`](../gateway/README.md)) | Off | `gateway` |
| `aws_bedrockagentcore_api_key_credential_provider.this` | Off | `api_keys`, `model.api_key` |
| `aws_bedrockagentcore_browser.this[0]`, `module.browser_role[0]` | Off | `browser` |
| `aws_bedrockagentcore_code_interpreter.this[0]` | Off | `code_interpreter` |
| `aws_cloudcontrolapi_resource.endpoint` (harness), `aws_bedrockagentcore_agent_runtime_endpoint.this` (runtime) | Off | `endpoints` |
| `aws_bedrockagentcore_evaluator.this`, `aws_bedrockagentcore_online_evaluation_config.this[0]`, `module.evaluation_role[0]` | Off | `evaluation` |
| `aws_bedrockagentcore_resource_policy.agent` (runtime), `module.caller_role[0]` (harness) | Off | `shared_with` |
| `aws_bedrockagentcore_resource_policy.memory[0]` | Off | `memory.shared_with` |
| `module.log_group[0]`, `module.log_export[0]` | Off | `logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | Off | `alarms` |

#### Harness or runtime

| You want | Use |
| --- | --- |
| A chat or helper with tools, without code | `harness` |
| More programs for the agent, such as `git` or Node.js | `harness` with `container` |
| Your own framework (Strands, LangGraph, CrewAI), several agents that work together, or a fixed order of steps | `runtime` |
| An MCP server or an agent that other agents call (A2A) | `runtime` with `protocol` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Tools from Lambda, an API or a knowledge base | `gateway` for this agent alone, `gateways` for one that several agents use |
| A server that speaks MCP, without policies and limits | `mcp_servers` |
| A person who says yes before something happens | `functions`. Your app gets the question and answers it |
| The agent knows what was said in the last session | `memory = {}` |
| The agent knows the user after weeks | `memory.strategies` |
| Rules for questions and answers | `guardrail`, from [`ai/bedrock`](../../bedrock/README.md) |
| Costs for each app | A model profile from [`ai/bedrock`](../../bedrock/README.md) as `model.id` |
| Private databases and APIs | `network` |
| Users with a login of Cognito, Entra ID or Okta | `jwt` |
| Try a new version before everybody gets it | `endpoints` |

#### Model

| `provider` | Needs | Also takes |
| --- | --- | --- |
| `bedrock` (default) | `id` | `invoke_arns`, `api_format`: `converse_stream` (default), or `responses` and `chat_completions` for models on the OpenAI-like endpoint of Bedrock |
| `openai` | `id`, `api_key` | `api_format`: `responses` (default) or `chat_completions` |
| `gemini` | `id`, `api_key` | `top_k` |
| `litellm` | `id`, such as `anthropic/<model>` or `bedrock/<model>` | `api_key`, `api_base` |

All take `max_tokens` (for each answer), `temperature`, `top_p` and `additional_params` (JSON that goes to the model as it is).

- **`id` is a model ID or a profile ID**, such as `eu.anthropic.claude-sonnet-5-5`, or the ARN of an application profile. The module works out the rights from an ID: the profile
  in your Region, and its model in every Region, because AWS picks the Region. For an ARN give `invoke_arns`: `model_invoke_arns` of `ai/bedrock` has them.
- The account needs access to the model first. See [`account-settings/bedrock`](../../../account-settings/bedrock).
- A profile that starts with `global.` may answer from any commercial Region. Take one with your part of the world, such as `eu.`, when texts must stay there.
- **New Claude models, such as Sonnet 5.5, refuse `temperature`, `top_p` and `top_k`.** The call then fails, not the apply.
- With `type = "runtime"` your code calls the model. The module gives the right and `AGENT_MODEL_ID`.

#### Fields of the larger inputs

| Input | Fields |
| --- | --- |
| `model` | See [Model](#model). `api_key = { secret_arn, json_key, kms_key_arn }` |
| `memory` | `existing = { arn, search = { namespace, strategy_id } }`, `name`, `search`, `retention_days` (7 to 365), `strategies[*] = { type, namespace, reflection_namespace, prompts = { extraction, consolidation, reflection } }`, `model = { id, invoke_arns }`, `role.arn`, `managed_policy_arns`, `shared_with[*] = { role_arn, write }` |
| `browser` | `existing.arn`, `recording = { bucket, prefix, kms_key_arn }`, `signing` (tells web sites that it is a known bot), `in_vpc`, `role.arn`, `managed_policy_arns` |
| `code_interpreter` | `existing.arn`, `internet`, `in_vpc`, `role.arn` |
| `evaluation` | See [Scores](#scores). `role.arn` and `managed_policy_arns` are for `online` |
| `gateway` | `targets`, `api_keys`, `oauth_clients`, `mcp`, `policies`, `policy_mode`, `policy_checks`, `rate_limits`, `interceptors`, `gateway_name`, `error_details`, `role`, `managed_policy_arns`, `logs`, `traces`, `alarms`: all as in [`ai/agentcore/gateway`](../gateway/README.md). It uses the key and the boundary of the agent |

#### Tools of a harness

| Input | Name for the agent | Runs |
| --- | --- | --- |
| `tools.builtin` | `read`, `shell` ... | In the microVM of the session |
| `gateway`, `gateways` | `gateway` or your label | Behind the gateway, with the role of the gateway |
| `mcp_servers` | Your label | On the server |
| `browser`, `code_interpreter` | `browser`, `code_interpreter` | In a session of its own |
| `functions` | Your name | **In your app**. The answer stops with `tool_use`, and your app sends the result in the next call |

- **AWS allows everything when nothing is listed**, also `shell` and writing files, and new tools later. So the module always sends a list: `todo_write`, everything that you connect,
  and nothing else.
- `builtin`: `shell`, `read`, `write`, `edit`, `web_fetch`, `retrieve_context` (keeps long results out of the conversation), `subagent` (a helper with the same tools) and
  `todo_write`. The module does not check the names, because AWS adds new ones.
- `tools` in `gateways` and `mcp_servers`, and `tools.gateway`, allow only some tools. The tools of a gateway have the name `<target>___<tool>`, so `orders___*` is a whole target.
- **This list does not stop commands.** A role with `bedrock-agentcore:InvokeAgentRuntimeCommand` runs any command in the session, without the model. `invoke_policy_json` leaves it out.
- `headers` of an MCP server name a label of `api_keys`. **The secret holds the whole value of the header**, such as `Bearer abc`. The module takes no other headers, so that no key ends
  up in the Terraform state.

#### What your code gets

With `type = "runtime"` nothing is connected by itself. The role has the rights, and the code gets these environment variables, each only when the part is on:

| Variable | Value |
| --- | --- |
| `AGENT_NAME` | Name of the agent. A harness has it too |
| `AGENT_MODEL_ID` | `model.id` |
| `AGENT_GUARDRAIL_ARN`, `AGENT_GUARDRAIL_VERSION` | Send both with each model call. Without that the guardrail does nothing |
| `AGENT_MEMORY_ID` | ID of the memory, or the whole ARN with `memory.existing`. AWS takes both |
| `AGENT_GATEWAYS` | JSON: label to the MCP address. The own gateway is `gateway`. Sign each call with the role (SigV4, service `bedrock-agentcore`) |
| `AGENT_MCP_SERVERS` | JSON: label to `url` and `headers`, a header name to a label of `api_keys` |
| `AGENT_API_KEYS` | JSON: label to the name of the saved key, for `GetResourceApiKey` or `@requires_api_key` of the AgentCore SDK |
| `AGENT_BROWSER_ID`, `AGENT_CODE_INTERPRETER_ID` | ID for a new session |
| `UNIFIED_TRACES_DESTINATION_ENABLED` | `true` with `evaluation.online`, so that the traces are in the log group of the agent |

Your code must listen on `0.0.0.0`: port 8080 for `http` (`/invocations`, `/ping`) and `agui`, port 8000 for `mcp` (`/mcp`), port 9000 for `a2a`. An image is for `linux/arm64`, see the
[contract](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-service-contract.html).

`runtime.code` takes a zip in S3 for Python 3.12, 3.13 or 3.14. AWS has ended Python 3.10 and 3.11, and Node.js 22 ends in April 2027, so the module refuses them
([list](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-code-deploy-supported-runtimes.html), checked on 2026-12-25). Use an image for Node.js. A new zip under the same name is not
seen: use a new `prefix`, or set `version_id`.

AWS runs new runtimes on its platform version `V2` where it has it. Each change then takes some minutes, and the code must answer its health check while AWS prepares it.

#### Memory

| `memory` | You get |
| --- | --- |
| `null` (default) | Nothing is kept. **AWS would turn on a memory by itself**, so the module turns it off by name |
| `{}` | Messages of each session, for 30 days. No model is called |
| `{ strategies = {...} }` | Long-term memory too: AWS reads the messages with a model and keeps what matters, **without an end date** |
| `{ existing = { arn } }` | A memory that you have, for example of another agent |

| `type` | Keeps | Default `namespace` |
| --- | --- | --- |
| `semantic` | Facts | `/strategies/{memoryStrategyId}/actors/{actorId}/` |
| `user_preference` | What the user likes | The same |
| `summary` | A summary of each session | The same with `sessions/{sessionId}/` at the end |
| `episodic` | What was tried and what worked, and lessons from it (`reflection_namespace`) | The same as `summary`. Lessons: for each actor |

- **`actorId` keeps users apart.** Your app must send it with each call. Without it, and with a `namespace` without `{actorId}`, one user can see what another one said.
- `prompts` replace the instructions of AWS for a strategy. Give every step: `consolidation` for `summary`; `extraction` and `consolidation` for `semantic` and `user_preference`;
  and `reflection` too for `episodic`. Start from the [text of AWS](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/built-in-strategies.html). They run with
  `memory.model` in your account and a role of their own. Without `prompts` AWS chooses the model.
- At most 6 strategies, and each type once without `prompts`.
- **A harness searches only one strategy.** `search` is its label, needed as soon as there are two. AWS could search all of them, but the Terraform provider can set only one, and without
  one the apply fails ([issue 49594](https://github.com/hashicorp/terraform-provider-aws/issues/49594)). The harness puts up to 10 results from it, with a score of at least 0.25, before each question.
  **The other strategies are still written**, and you pay for them. Apps read them with `RetrieveMemoryRecords`, a runtime reads all by itself. So give a harness more than one only if an app uses them.
- A `summary` keeps the default `namespace` for one session. As `search` it finds only the summary of the same session: take `semantic` or `user_preference` there.
- `existing` with strategies needs `existing.search` for a harness: `namespace`, with the ID in place of `{memoryStrategyId}`, and `strategy_id`. Leave it out only for a memory without strategies, or the apply fails.
  `aws bedrock-agentcore-control get-memory --memory-id <id>` shows both.

**The memory is the only data here that nobody can make again, and AWS has no deletion protection for it.** So the module stops the plan when a change would make a new one:

| Change | What happens |
| --- | --- |
| Another name (`application`, `environment`, `name`, `agent_name`) | The plan stops and says which `memory.name` keeps the memory |
| `kms_key_arn` or `encryption` | The plan stops. AWS cannot change the key of a memory |
| Another `type`, or `prompts` on or off, for a label | The plan stops. Use a new label |
| **Remove a strategy, `memory = null`, `existing`, or destroy** | **Deleted.** The plan shows it as `destroy` |
| `retention_days` | Only for new messages |
| Another `namespace` | Only for new records. **The old ones stay in AWS, but the agent does not find them any more.** Use a new label to keep both |
| `type` of the agent | The memory stays |

To keep a copy, read it with `ListMemoryRecords` and `ListEvents` first. AWS Backup does not support it.

#### Endpoints

Each change makes a new version. `DEFAULT` always runs the newest one. An entry in `endpoints` stays on its version until you raise the number:

1. Apply the change. `DEFAULT` runs the new version, `live` the old one.
2. Test with `DEFAULT`.
3. Set `live = { version = 7 }` and apply again. Go back in the same way.

The number of the newest version: `aws bedrock-agentcore-control list-harness-versions --harness-id <id>`, or `list-agent-runtime-versions --agent-runtime-id <id>`.
A new agent starts again at version 1, see [Lifecycle and recreation](#lifecycle-and-recreation).
**Tools, memory and the role are the same for all versions.** An old version cannot use a gateway or a right that you removed.

#### Call the agent

```python
import boto3, uuid

client = boto3.client("bedrock-agentcore")
answer = client.invoke_harness(
    harnessArn=AGENT_ARN,                     # output arn
    runtimeSessionId=str(uuid.uuid4()),       # at least 33 characters, the same for one conversation
    actorId="customer-1042",                  # keeps the memory of users apart
    messages=[{"role": "user", "content": [{"text": "Where is order 1042?"}]}],
)
for event in answer["stream"]:
    print(event.get("contentBlockDelta", {}).get("delta", {}).get("text", ""), end="")
```

A runtime uses `invoke_agent_runtime(agentRuntimeArn=AGENT_ARN, runtimeSessionId=..., payload=...)`. Both take `qualifier="live"` for an endpoint. With `jwt` send the token in the
header `Authorization` over HTTPS; the SDK signs with IAM and does not work.

#### Scores

`evaluation` needs [Transaction Search](../../../account-settings/cloudwatch/README.md) in the account.

| Field | Meaning |
| --- | --- |
| `evaluators` | Your own. A model reads the conversation: `instructions` with a placeholder such as `{context}`, `ratings` (all with `value`, or none), `model`. Or `lambda`, a function that scores |
| `evaluators[*].level` | `session` (default), `trace` (one question and answer) or `tool_call`. Each has its [placeholders](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/create-evaluator.html) |
| `online.builtin` | Evaluators of AWS, such as `Builtin.Helpfulness` and `Builtin.GoalSuccessRate`, [list](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/built-in-evaluators-overview.html) |
| `online.sampling_percent` | How many sessions get a score, 10 by default |
| `online.endpoint` | Which calls get a score: `DEFAULT`, or one name of `endpoints`. AWS takes only one. **Name the endpoint that your apps use** |
| `online.enabled` | `false` pauses it |
| `online.log_group_names` | Where the traces are. At most 10. Default: the log group of `online.endpoint`. In a Region where AWS still collects them for the account: `["aws/spans"]` |

- **AWS locks an evaluator while it is used.** To change one: `enabled = false` and apply, change it and apply, then turn it on again. Or use a new label: the module
  first takes the old one out of `online` and then deletes it.
- The scores are in `/aws/bedrock-agentcore/evaluations/results/<ID>`. AWS makes this log group without an end date and without your key.

#### Alarms

Off by default. The metrics are in `AWS/Bedrock-AgentCore`, summed over 5 minutes for this agent.

| Key | Fires when | Default |
| --- | --- | --- |
| `system_errors` | Calls fail inside AgentCore | 1 |
| `throttles` | AWS refuses calls | 1 |
| `user_errors` | Calls are wrong, or the agent fails | Needs a threshold |
| `invocations` | Too many calls, such as a loop | Needs a threshold |
| `latency` | The average answer takes too long, in milliseconds | Needs a threshold |
| `memory_errors` | Requests to a memory of this module fail | 1 |

The own gateway has its own alarms in `gateway.alarms`. There are no `alerts`: AWS documents no EventBridge events for AgentCore.

#### Logs

| Log | Where | Retention and key |
| --- | --- | --- |
| **The agent itself, always on**: output of the code and traces, with questions and answers | `/aws/bedrock-agentcore/runtimes/<runtime ID>-<endpoint>` | **AWS makes it, without an end date and with a key of AWS.** Its name is not known before |
| `logs.types`: `application` and `usage` of a runtime, `memory` | `/aws/vendedlogs/bedrock-agentcore/<application>-<environment>-<name>/agent` | 3 days and your key |

Set the retention once after the first apply, for `DEFAULT` and each endpoint. The runtime ID is the end of `runtime_arn`:

```bash
aws logs put-retention-policy --log-group-name "/aws/bedrock-agentcore/runtimes/<runtime ID>-DEFAULT" --retention-in-days 30
aws logs associate-kms-key --log-group-name "/aws/bedrock-agentcore/runtimes/<runtime ID>-DEFAULT" --kms-key-id <key ARN>
```

A new agent has a new ID, and so a new log group; the old one stays.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `shared_with` with exact roles. Harness: they assume `caller_role_arn`. Runtime: they call it directly, and their own policy must allow it too. Memory: `memory.shared_with`, with the whole ARN as the memory ID. With `jwt` no AWS account is needed |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key, model and gateways of that Region. Not every part is in every Region, see the [list](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agentcore-regions.html) |
| Copy it to other Regions | Not supported by AWS. Make one in each Region. The memory is not copied |

- AWS documents no policy for a harness, so the module makes a role for it. The other account gives its own role `sts:AssumeRole` on `caller_role_arn`.
- A gateway of another account must name the role of this agent. The role is made first, so take `role_arn` of this module there, or write the ARN by its [name](#names) when both are in one stack.
- An image, bucket or secret of another account needs a policy there. Use a secret of the same account and Region.

#### One for many, or one each?

An agent has no fixed price, so make one for each job. That keeps its rights and its prompt small. Several agents can share a gateway (`gateways`) and a memory (`memory.existing`): make
the gateway with its own module, and the memory with the agent that lives longest.

#### Names

| Thing | Name |
| --- | --- |
| Agent, memory, browser, code interpreter, scores | `<application>_<environment>_<name>`, with every `-` as `_`, because AWS allows no `-`. At most 40 characters for a harness and 48 for a runtime; a longer one stops the plan. Then set `agent_name` |
| Evaluator | `<agent>_<label>` |
| Saved key | `<application>-<environment>-<name>-agent-<label>` |
| Roles | `<application>-<environment>-<name>-agent-<run, memory, browser, evaluation or caller>-<region>` |

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name`, `agent_name`, `type` | **New agent with a new ID and ARN** |
| `jwt` on or off | New agent: AWS cannot change how callers log in |
| `memory` on, off or to another one, strategies, `search` | In place. See [Memory](#memory) for what is deleted |
| `runtime`: from `image_uri` to `code` or back | New runtime |
| Everything else of the agent | In place, as a new version. Open sessions keep the old one until they end |
| **Remove the last tool, all `skills` or `container` of a harness** | The provider cannot empty these, and the apply fails with "inconsistent result after apply" ([51009](https://github.com/hashicorp/terraform-provider-aws/issues/51009)). See [below](#empty-the-tools-of-a-harness) |
| `limits.max_tokens` removed | The plan stops. AWS keeps the old value: set a high number |
| Any setting of `browser` or `code_interpreter`, also `network` with `in_vpc` | New browser or code interpreter. Open sessions of it end |
| `encryption = "aws_key"` with own evaluators | AWS cannot take a key away from an evaluator. Use new labels |
| `endpoints`: name | New endpoint. `version` and `description` in place |

- A new agent has a new ARN: callers in the same stack get it in the same apply, others need it from you. Open sessions end, and the agent is away for some minutes.
- **A new agent starts again at version 1. Set `version` of every endpoint to 1 or leave it out in the same change.** With an old number the apply fails when the old agent is already gone.

##### Empty the tools of a harness

Clear the field in AWS, then let Terraform read it. The harness keeps its ARN:

```bash
aws bedrock-agentcore-control update-harness --harness-id <id> --tools '[]'                  # the last tool
aws bedrock-agentcore-control update-harness --harness-id <id> --skills '[]'                 # all skills
aws bedrock-agentcore-control update-harness --harness-id <id> --environment-artifact '{}'   # the image
terraform apply -refresh-only
```

#### Why the plan stays empty

- The module always sends what AWS would fill in: network, limits, tools with their ARN, the summary of long conversations, the format of the model, the one strategy to search, and `memory` off.
- An endpoint without `version` keeps the number that AWS chose.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_bedrockagentcore_harness` | `harness_name`, `execution_role_arn`, `tags` | `agent_name`, `role`, `tags` |
| | `model` | `model`, `guardrail` |
| | `system_prompt`, `allowed_tools`, `tool`, `skill` | `system_prompt`, `tools`, `gateway`, `gateways`, `mcp_servers`, `browser`, `code_interpreter`, `functions`, `skills` |
| | `memory.agentcore_memory_configuration.arn`, `retrieval_config`, `memory.disabled` | `memory`, `memory.search`, `memory.existing.search` |
| | `max_iterations`, `max_tokens`, `timeout_seconds`, `lifecycle_configuration` | `limits` |
| | `truncation` | Not an input: old messages become a summary, the last 10 stay |
| | `environment_artifact`, `environment_variables`, `network_configuration`, `authorizer_configuration` | `container`, `environment_variables`, `network`, `jwt` |
| | Not used: `managed_memory_configuration`, `actor_id`, `messages_count`, `outbound_auth.oauth`, `filesystem_configuration`, `private_endpoint`, `allowed_workload_configuration` | See [Not covered](#not-covered) |
| `aws_bedrockagentcore_agent_runtime` | `agent_runtime_artifact`, `protocol_configuration`, `request_header_configuration` | `runtime` |
| | `description`, `environment_variables`, `lifecycle_configuration`, `network_configuration`, `authorizer_configuration` | Set by the module, `environment_variables`, `limits`, `network`, `jwt` |
| `aws_bedrockagentcore_agent_runtime_endpoint` | All | `endpoints` |
| `aws_bedrockagentcore_memory` | `name`, `event_expiry_duration`, `encryption_key_arn`, `memory_execution_role_arn` | `memory`, `kms_key_arn` |
| `aws_bedrockagentcore_memory_strategy` | `type`, `namespace_templates`, `reflection_configuration`, `configuration` | `memory.strategies`, `memory.model` |
| `aws_bedrockagentcore_browser` | `network_configuration`, `recording`, `browser_signing`, `execution_role_arn` | `browser`, `network` |
| `aws_bedrockagentcore_code_interpreter` | `network_configuration`, `execution_role_arn` | `code_interpreter`, `network` |
| `aws_bedrockagentcore_evaluator` | `level`, `llm_as_a_judge`, `code_based`, `kms_key_arn` | `evaluation.evaluators`, `kms_key_arn` |
| `aws_bedrockagentcore_online_evaluation_config` | `evaluator`, `sampling_config`, `session_config`, `execution_status`, `log_group_names` | `evaluation.online` |
| `aws_bedrockagentcore_resource_policy` | All | `shared_with`, `memory.shared_with` |
| `aws_bedrockagentcore_api_key_credential_provider` | `api_key_secret_config` | `api_keys`, `model.api_key` |

#### Not covered

| Left out | Reason |
| --- | --- |
| Memory that AWS makes with the harness (`managed_memory_configuration`) | It is deleted with the harness, takes no own prompts, and cannot be shared by this module |
| `messages_count`, `actor_id` of the harness, number and score of the results | AWS chooses the first two. The module sends 10 results and 0.25 |
| `truncation` | The summary fits most agents. A call can bring its own setting |
| `runtime.platform_version` | AWS chooses the newest one of the Region |
| Gateways with a login by token | The own gateway and `gateways` use IAM. The role is the safer login |
| Headers of MCP servers as text | They would tempt to write a key into the state |
| Files that stay between sessions | The storage of AWS for this is in preview. EFS and S3 Files need a VPC and more rights. Use S3 through a tool |
| Login service in a private network (`private_endpoint`), `allowed_workload_configuration` | Rare. Use IAM or a gateway |
| Memory: `indexed_key`, `memory_record_schema`, `stream_delivery_resources`, self-managed strategies | Rare, and a removed `indexed_key` deletes the memory |
| Browser: `certificate`, `enterprise_policy`, profiles (`aws_bedrockagentcore_browser_profile`). Code interpreter: `certificate` | Rare |
| Filters for scores, `stop_sequences` and other model settings of an evaluator | Rare |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-25).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| **Search in more than one memory strategy of a harness** (`retrievalConfig`) | `update-harness --memory`, but then every plan shows a change and an apply can fail | Wait for [issue 49594](https://github.com/hashicorp/terraform-provider-aws/issues/49594). One `semantic` strategy is enough for most agents |
| Hooks of a harness: a function that checks each call or tool (`hooks`) | `aws bedrock-agentcore-control update-harness --hooks` | Use policies and interceptors of the gateway |
| MCP server with IAM login (`remoteMcp.outboundAuth`) | The same, with `--tools` | Put the server behind the gateway |
| Own address for OpenAI (`apiBase`) | `update-harness --model` | `provider = "litellm"` with `api_base` |
| End date of long-term memory (`recordExpirySpecification`, 31 days or more) | `aws bedrock-agentcore-control update-memory` | **Set it when conversations hold personal data** |
| Platform version of a harness | AWS decides | - |
| Size, x86, servers of your own (`resourceConfigurations`, `cpuConfigurations`, `capacityProviderConfiguration`), port and path, warm-up hook, workload identity template (preview) of a runtime | `aws bedrock-agentcore-control update-agent-runtime`. x86 only at the start | The default size is 2 vCPU and 8 GB |
| Place of the scores, name patterns for log groups, evaluators with several dimensions | `aws bedrock-agentcore-control create-online-evaluation-config` | - |

#### What Terraform does not show

- A change by hand of the fields in the table above, and of the retention of the log group that AWS makes.
- What a caller sends with a call of a harness: an own model, prompt or tools for this one call.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| No access to the model | The call ends with `AccessDeniedException` | [`account-settings/bedrock`](../../../account-settings/bedrock) |
| Only the tags of a harness change, also `default_tags` | The apply fails with `invalid result object after apply`, but the tags are written | Apply again. Error of the provider, [51711](https://github.com/hashicorp/terraform-provider-aws/issues/51711) |
| The model refuses a setting | The call ends with `ValidationException`, such as for `temperature` | Leave `temperature`, `top_p` and `top_k` out |
| The model is not in your Region | `ValidationException` in the call | Use a profile such as `eu.<model>` |
| An MCP server or gateway does not answer | The tools are missing. The error is in the log group of the agent | Address, key, `network` |
| A secret without the field `json_key`, or without a value | The call fails | Write the value by hand |
| In a VPC the session does not start | Time-out of the image | The subnets need a NAT gateway, or endpoints for `ecr.dkr`, `ecr.api`, `s3`, `logs` and `bedrock-runtime` |
| A subnet in a zone that AgentCore does not support | The apply fails | [List of zones](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agentcore-vpc.html) |
| The image has no `/bin/bash`, `tar`, or no right to write to `/tmp` | Skills and `shell` fail | [Rules for the image](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/harness-environment.html) |
| The agent runs in circles | High costs, `max_iterations_exceeded` in the answer | `limits`, `alarms.thresholds.invocations` |
| The agent does what a web page or mail tells it | Wrong tool calls | Few tools, policies on the gateway, `functions` for a yes, `guardrail` |
| The key is off or deleted | Memory and scores fail | Turn it on. A deleted key takes the memory with it |

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Agents in an account and Region (a harness counts as one) | 1,000 | Yes |
| Endpoints of an agent | 10 | Yes |
| Open sessions | 5,000 in N. Virginia and Oregon, 2,500 elsewhere | Yes |
| New sessions for each second | 25 | Yes |
| Life of a session | 8 hours | No |
| Memories in an account and Region | 150 | Yes |
| Strategies of a memory | 6 | No |
| Browsers, code interpreters | 1,000 each | Yes |
| Evaluators for `online` | 10 in the provider, 25 in AWS | No |
| Environment variables | 50 of AWS, 30 for you here | No |

See [AgentCore quotas](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/bedrock-agentcore-limits.html).

### Security & Compliance Guardrails

- **Every part is off by default**, and each one adds only its own right to the role: this model, this memory, these gateways, these secrets.
- **Nobody may call the agent without a policy.** `invoke_policy_json` allows only calls, no commands and no changes.
- **Only ARNs of secrets.** The module never reads a key and saves only a pointer to your secret. **The prompt, `environment_variables` and addresses are in the Terraform state**: no secrets there.
- `*` is used only where AWS has no other way: `xray`, `cloudwatch:PutMetricData` (only for the namespace `bedrock-agentcore`), the login to ECR and to the OpenAI-like endpoint, and
  `logs:DescribeLogGroups` and `logs:GetQueryResults` for scores. The browser and code interpreter of AWS are named with `*` inside the account of AWS, as in its docs. The model behind a profile is allowed
  in all Regions, because AWS picks one. So are the guardrail profiles of AWS (`guardrail-profile/*` in the account of the guardrail): a guardrail with the Standard tier needs them in every Region of
  its profile, and they do nothing without the guardrail.
- The role of a runtime trusts AgentCore only for your account and Region. For a harness only for your account, because AWS documents no source ARN for it.
- The role has no `GetWorkloadAccessTokenForUserId`: with it, code could get tokens for any user name. Add it with `managed_policy_arns` if you need it.
- **`code_interpreter` of your own has no internet by default** and no AWS rights. The one of AWS is a sandbox too.
- With `network` the module opens no port. The security groups are yours: allow `443` out. The complete example skips the scanner rule `AWS-0104` for this,
  because the browser and the model need the internet.

#### Data and where it is

| Data | Where | How long | Key |
| --- | --- | --- | --- |
| Session: files and memory of the microVM | AgentCore | Until the session ends, 8 hours at most | AWS |
| Messages (`memory`) | AgentCore Memory | `retention_days`, 30 by default | Yours |
| Long-term memory | AgentCore Memory | **Until you delete it** | Yours |
| Questions, answers and traces | Log group of the agent, or `aws/spans` | **Until you set a retention** | AWS, until you set yours |
| Recordings of the browser, with everything on the page | Your bucket | Rule of your bucket | Your bucket |
| Scores with reasons | Log group for scores | **Until you set a retention** | AWS |
| Questions and answers at OpenAI, Gemini or others | The provider | Its rules | - |

All of these can hold personal data. To delete a user, delete the records of the `actorId` in the memory; the logs only end by time.

#### Encryption

| `encryption` | Result | `kms_key_arn` |
| --- | --- | --- |
| `customer_key` (default) | Memory, own evaluators, own gateway and `logs` use your key | Needed as soon as one of them is on |
| `aws_key` | A key of AWS | Leave it out |

The agent itself takes no key in the provider. TLS is always on.

| Who needs the key | Actions | When |
| --- | --- | --- |
| The role that runs Terraform | `kms:CreateGrant`, `kms:Decrypt`, `kms:DescribeKey`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:ReEncrypt*` | `memory`, `evaluation` |
| `bedrock-agentcore.amazonaws.com`, with `aws:SourceArn` of the evaluators | `kms:Decrypt` | Own evaluators with `online` |
| `logs.<region>.amazonaws.com`, `delivery.logs.amazonaws.com` | As in the complete example | `logs` |
| The gateway | See [its README](../gateway/README.md) | `gateway` |

A key of `security/kms` lets IAM policies of the account decide, so only the services need a statement. **Do not name `role_arn` of this module in the policy of the same key**: Terraform would
need the key for the memory and the memory for the role.

#### Your own role

`role` takes a role that trusts `bedrock-agentcore.amazonaws.com`. It needs the rights of the parts that you use, see `iam.tf`. The module then does not change it.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AgentCore. The module stops the plan before a change replaces the memory. A destroy deletes it |
| Backup | Not supported by AgentCore or AWS Backup. The agent is in your code; the memory can only be read out |
| Encryption | Memory, evaluators, gateway and logs with your key by default |
| Encryption in transit | Always. MCP servers and login services only with `https` |
| Logging | The agent always writes its own log group. More logs are off, 3 days |
| Alarms | Off. No alerts, because AWS sends no events |
| IAM | One role with only the rights of the parts that are on. More with `managed_policy_arns`, a boundary, or your own `role` |
| Public access | None. The address is reachable from the internet, but only with IAM, or a token with `jwt` |
| High availability | AgentCore is Regional. `network` needs two subnets |
| Secrets | Only ARNs. None in the state, none is created |
| Cost | Nothing while nobody calls, except stored memory. `limits` on by default |

#### Cost

You pay by use, [prices](https://aws.amazon.com/bedrock/agentcore/pricing/). There are no amounts here, because they change.

| What | When you pay |
| --- | --- |
| Model | Each question, each tool result that goes back to the model, each new try. The prompt, the history and the list of tools are sent every time |
| Session | CPU while it works, memory **until it ends**: `limits.idle_seconds` after the last call |
| `memory` | Each message, each search, and long-term records by month. With `prompts` also the model in your account |
| `evaluation` | Model calls for each session with a score. `sampling_percent` limits it |
| `browser`, `code_interpreter`, `gateway` | While they are used |
| `guardrail` | Each text that is checked |
| Logs and traces | CloudWatch, by size |

`limits.max_tokens` is the best brake for one call. A budget in AWS Budgets is the brake for all of them.

#### Known caveats

- The first apply of a harness takes some minutes. With `endpoints` each one takes some more.
- `depends_on` on this module works: names of roles do not depend on the Region of the plan.
- With `functions`, answer a call before you send the next question, or AWS refuses it.
- An agent that gets its own new version loses nothing, but AWS starts new sessions with the new prompt at once. Use `endpoints` in production.

**Not confirmed.** The AWS docs do not say it, and the sandbox test has not run:

- With `shared_with` on a runtime: that roles of the own account still need only their IAM policy. Two pages of AWS say it, one sentence says the opposite.
- That AWS finds records with the ID of the strategy in place of `{memoryStrategyId}` in the namespace. The sandbox part below says how to check it.
- That AWS forgets the role of the memory when the last `prompts` are removed. If not, every plan shows this change; nothing breaks.
- That the browser needs its right on logs (`/aws/bedrock-agentcore/*`). AWS lists it for recordings with `*`.
- That AWS makes the log group of the agent before `online` looks for it. If the apply fails there, call the agent once and apply again.
- That a harness reads a memory or a gateway of another account.
- That a removed strategy also deletes its records.
- That the metrics have the ARN of the runtime in the dimension `Resource`, also for a harness. AWS shows this only for the usage metrics. Look once in CloudWatch after the first calls.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | >= 1.17.0 |
| hashicorp/aws | >= 6.75.0 |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet.

## Usage Examples

### Minimal Working Example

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

module "support_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "support"
  model         = { id = "eu.anthropic.claude-sonnet-5-5" }
  system_prompt = "You answer questions about orders of the shop. Be short and friendly."
}
```

### Complete Production Example

A harness with everything that works together: a model profile and guardrail, a gateway of its own and one of another account, an MCP server with a key, memory, browser, code interpreter, scores,
an endpoint, and a partner in another account. Not in it, because it excludes something else: `type = "runtime"` (next example), `jwt` (not with `shared_with`), `existing` parts, `role`,
`encryption = "aws_key"` and `agent_name`.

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

provider "aws" {
  alias  = "partner"
  region = "eu-central-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id   = "111122223333"
  region       = "eu-central-1"
  partner_role = "arn:aws:iam::444455556666:role/partner-prod-portal"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support"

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
    evaluation = {
      service         = "bedrock-agentcore.amazonaws.com"
      actions         = ["kms:Decrypt"]
      source_accounts = [local.account_id]
      source_arns     = ["arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:evaluator/*"]
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "docs_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "docs-api-key"
  description = "JSON with the field api_key: Bearer and the token. Write the value by hand."
  kms_key_arn = module.kms.arn
}

module "bedrock" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support"
  kms_key_arn = module.kms.arn

  models = {
    chat = { model_arn = "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.anthropic.claude-sonnet-5-5" }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    public = { type = "public", cidr_blocks = { eu-central-1a = "10.20.0.0/24", eu-central-1b = "10.20.1.0/24" } }
    agents = { type = "private", cidr_blocks = { eu-central-1a = "10.20.16.0/20", eu-central-1b = "10.20.32.0/20" } }
  }

  nat               = { mode = "regional" }
  gateway_endpoints = { s3 = { enabled = true } }
}

#trivy:ignore:AWS-0104
module "agent_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support-agent"
  description = "Agents of the shop"
  vpc_id      = module.vpc.id
  egress      = { https = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, description = "Model, tools and web pages" } }
}

module "support_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support"
  tags        = { Team = "support" }
  kms_key_arn = module.kms.arn

  type          = "harness"
  system_prompt = "You answer questions about orders. Look up the order first. Ask for an approval before you pay money back."

  model = {
    id          = module.bedrock.model_arns["chat"]
    invoke_arns = module.bedrock.model_invoke_arns["chat"]
    max_tokens  = 4096
  }

  guardrail = {
    arn         = module.bedrock.arn
    version     = module.bedrock.guardrail_version
    kms_key_arn = module.kms.arn
  }

  tools = {
    builtin = ["read", "retrieve_context", "todo_write"]
    gateway = ["orders___*"]
  }

  gateway = {
    targets = {
      orders = {
        description = "Orders of the shop"

        lambda = {
          arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-orders:live"

          tools = {
            get_order = {
              description = "Gets one order with its lines."
              input_schema = jsonencode({
                type       = "object"
                properties = { order_id = { type = "string", description = "Number of the order, such as 1042" } }
                required   = ["order_id"]
              })
            }
          }
        }
      }
    }
  }

  gateways = {
    company = { arn = "arn:aws:bedrock-agentcore:${local.region}:777788889999:gateway/company-prod-tools-a1b2c3d4e5", tools = ["handbook___*"] }
  }

  api_keys = {
    docs = { secret_arn = module.docs_key.arn, kms_key_arn = module.kms.arn }
  }

  mcp_servers = {
    docs = { url = "https://docs.example.com/mcp", headers = { Authorization = "docs" }, tools = ["search"] }
  }

  functions = {
    approve_refund = {
      description = "Asks a person of the support team if a refund is fine."
      parameters = jsonencode({
        type       = "object"
        properties = { order_id = { type = "string" }, amount = { type = "number" } }
        required   = ["order_id", "amount"]
      })
    }
  }

  skills = {
    s3 = { tone = { bucket = "shop-prod-skills", prefix = "tone/", kms_key_arn = module.kms.arn } }
  }

  container             = { image_uri = "${local.account_id}.dkr.ecr.${local.region}.amazonaws.com/shop-agent:1.0.0" }
  environment_variables = { LOG_LEVEL = "info" }

  limits = {
    idle_seconds         = 600
    max_lifetime_seconds = 7200
    max_iterations       = 20
    timeout_seconds      = 300
    max_tokens           = 50000
  }

  network = {
    subnet_ids         = module.vpc.subnet_ids["agents"]
    security_group_ids = [module.agent_security_group.id]
  }

  memory = {
    retention_days = 90

    strategies = {
      facts    = { type = "semantic" }
      sessions = { type = "summary" }

      orders = {
        type = "semantic"
        prompts = {
          extraction    = "Take only facts about orders and deliveries from the conversation. Leave out names, addresses and payment data."
          consolidation = "Compare new facts with the old ones. Use AddMemory for a new fact, UpdateMemory for a changed one, SkipMemory for the rest."
        }
      }
    }

    search      = "facts"
    model       = { id = "eu.amazon.nova-2-lite-v1:0" }
    shared_with = { reports = { role_arn = "arn:aws:iam::777788889999:role/reports-prod-reader" } }
  }

  browser          = { recording = { bucket = "shop-prod-recordings", kms_key_arn = module.kms.arn }, signing = true, in_vpc = true }
  code_interpreter = { in_vpc = true }

  endpoints = {
    live = { version = 1, description = "Used by the shop" }
  }

  evaluation = {
    evaluators = {
      polite = {
        description  = "Is the answer friendly?"
        instructions = "Read the conversation: {context}. Was the assistant polite and helpful?"
        model        = { id = "eu.amazon.nova-2-lite-v1:0" }
        ratings = {
          Polite = { value = 1, definition = "Friendly, and the question is answered." }
          Cold   = { value = 0.5, definition = "Correct, but short or unfriendly." }
          Rude   = { value = 0, definition = "Rude, or the question is ignored." }
        }
      }
    }

    online = { endpoint = "live", builtin = ["Builtin.Helpfulness"], sampling_percent = 5 }
  }

  shared_with = {
    partner = { role_arn = local.partner_role }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/shop-prod-read-products"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/workload-boundary"

  logs = { create = true, retention_in_days = 7 }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["throttles"]
    thresholds    = { latency = 60000, invocations = 1000 }
  }
}

module "shop_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "web"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { ask-agent = { json = module.support_agent.invoke_policy_json } }
}

module "partner_role" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  providers = { aws = aws.partner }

  application      = "partner"
  environment      = "prod"
  name             = "portal"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    ask-agent = {
      statements = { AssumeCallerRole = { actions = ["sts:AssumeRole"], resources = [module.support_agent.caller_role_arn] } }
    }
  }
}
```

### Runtime Example

Your own code as an image: an agent that other agents call with A2A, with memory, a shared gateway and a key for an API.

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
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
}

module "crm_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "crm-api-key"
  description = "JSON with the field api_key. Write the value by hand."
  kms_key_arn = module.kms.arn
}

module "reports_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  kms_key_arn = module.kms.arn
  type        = "runtime"

  runtime = {
    image_uri       = "${local.account_id}.dkr.ecr.${local.region}.amazonaws.com/shop-reports:1.4.0"
    protocol        = "a2a"
    request_headers = ["X-Amzn-Bedrock-AgentCore-Runtime-Custom-Tenant"]
  }

  model                 = { id = "eu.anthropic.claude-sonnet-5-5" }
  memory                = { strategies = { facts = { type = "semantic" } } }
  code_interpreter      = {}
  gateways              = { tools = { arn = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:gateway/shop-prod-tools-a1b2c3d4e5" } }
  api_keys              = { crm = { secret_arn = module.crm_key.arn, kms_key_arn = module.kms.arn } }
  environment_variables = { LOG_LEVEL = "info" }
  endpoints             = { live = { version = 1 } }
  shared_with           = { portal = { role_arn = "arn:aws:iam::444455556666:role/partner-prod-portal" } }
}

module "scheduler_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "nightly-reports"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies  = { ask-agent = { json = module.reports_agent.invoke_policy_json } }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name, <application>-<environment>-<name>. Changing it makes a new agent. | `string` | **Required** | Yes |
| `environment` | dev, staging or prod. Changes no default. Changing it makes a new agent. | `string` | **Required** | Yes |
| `name` | Last part of the name. Changing it makes a new agent. | `string` | **Required** | Yes |
| `tags` | Extra tags, at most 46. Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `agent_name` | Own name of the agent, when <application>_<environment>_<name> is too long for AWS: at most 40 characters for a harness and 48 for a runtime. Letters, digits and _. Changing it makes a new agent. | `string` | `null` | No |
| `type` | harness: AWS runs the agent, you give a model, a prompt and tools. runtime: AWS runs your own code. Changing it makes a new agent, the memory stays. | `string` | `"harness"` | No |
| `model` | The model. provider is bedrock, openai, gemini or litellm. invoke_arns are the ARNs that the role may call, from model_invoke_arns of ai/bedrock; empty works them out from a model or profile ID. The other fields are only for a harness. The README has every field. | `object({...})` | `null` | No |
| `guardrail` | A Bedrock guardrail, from ai/bedrock: arn, version, and kms_key_arn when it has a key. A harness checks each model call with it. A runtime gets it as AGENT_GUARDRAIL_ARN and AGENT_GUARDRAIL_VERSION and must use it in the code. trace is enabled or disabled. | `object({...})` | `null` | No |
| `system_prompt` | What the agent is and how it works. Required for a harness. It is in the Terraform state: no secrets. | `string` | `null` | No |
| `tools` | What a harness may use. builtin: tools of AWS, only todo_write by default; others are shell, read, write, edit, web_fetch, retrieve_context and subagent. gateway: names or patterns of tools of the own gateway, such as orders___*; empty allows all of them. | `object({...})` | `{}` | No |
| `functions` | Functions that your own app runs, such as an approval, by name. The agent stops and gives the call to your app. parameters is a JSON schema, made with jsonencode. Only for a harness. | `map(object({...}))` | `{}` | No |
| `skills` | Skills of a harness: folders with a SKILL.md. aws: patterns of skills of AWS. s3: a bucket and a prefix that ends with /. git: an https repository, with a token from api_keys if it is private. paths: folders in your own image. | `object({...})` | `null` | No |
| `container` | Own image for a harness, when the agent needs more programs: linux/arm64, from ECR. AWS does not run its start command. | `object({...})` | `null` | No |
| `runtime` | Your own agent code: image_uri (ECR, linux/arm64) or code (a zip in S3). protocol is http, mcp, a2a or agui. request_headers are headers of the caller that your code may read. The README has the variables that your code gets. | `object({...})` | `null` | No |
| `environment_variables` | Settings for your image or code. They are in the Terraform state: no secrets, use api_keys. Names that start with AGENT_ belong to this module. | `map(string)` | `{}` | No |
| `limits` | Limits against long and expensive runs. idle_seconds (900) and max_lifetime_seconds (28800) are for each session. max_iterations (75), timeout_seconds (3600) and max_tokens are for each call of a harness. max_tokens has no default, and AWS keeps the last value when you remove it. | `object({...})` | `{}` | No |
| `network` | Runs the agent in your VPC. Subnets in two zones or more, in zones that AgentCore supports, and your own security groups. The module opens no port. Null uses the network of AWS. | `object({...})` | `null` | No |
| `jwt` | Callers show a token of your login service in place of IAM. Give at least one of audiences, clients, scopes and claims: the name of a claim with value for an exact match, or any_of for a claim that is a list. Turning it on or off makes a new agent. | `object({...})` | `null` | No |
| `api_keys` | API keys for MCP servers, private git skills and your code, by label. Each is a secret of yours in Secrets Manager: the module never reads the value. json_key is the name of the key inside the secret. kms_key_arn is the key of the secret, when it has its own. | `map(object({...}))` | `{}` | No |
| `gateway` | Turns on a gateway of its own for this agent: tools from Lambda, OpenAPI, MCP servers, knowledge bases and others behind one address. The fields are the inputs of ai/agentcore/gateway with the same names, see its README. It takes only IAM, and only protocol mcp. Null is off. | `object({...})` | `null` | No |
| `gateways` | Gateways that exist already, by label, also of another account that shares them with this agent. They must take IAM. tools allows only some tools of a harness, by name or pattern; empty allows all of them. | `map(object({...}))` | `{}` | No |
| `mcp_servers` | MCP servers by address, by label. headers: name of a header to a label of api_keys; the secret holds the whole value, such as Bearer abc. tools allows only some tools of a harness, by name or pattern; empty allows all of them. | `map(object({...}))` | `{}` | No |
| `memory` | Memory of conversations. Null is off. {} keeps the messages for 30 days. strategies make long-term memory, by label: type is semantic, summary, user_preference or episodic. search is the one strategy that a harness searches. prompts are your own instructions and need model. existing takes a memory that you have. The README has every field. | `object({...})` | `null` | No |
| `browser` | A browser for web pages. Null is off, {} is the one of AWS. recording (S3), signing or in_vpc makes an own one. existing takes one that you have. Changing a setting makes a new browser. | `object({...})` | `null` | No |
| `code_interpreter` | A sandbox that runs code. Null is off, {} is the one of AWS. internet, in_vpc or role makes an own one. role is a role of yours for code that uses AWS. existing takes one that you have. Changing a setting makes a new one. | `object({...})` | `null` | No |
| `endpoints` | Named addresses that stay on one version of the agent, by name, next to DEFAULT, which always runs the newest one. version null takes the newest version at the first apply and stays there. | `map(object({...}))` | `{}` | No |
| `evaluation` | Scores for the answers. evaluators are your own, by label: a model with instructions and ratings, or a Lambda function. online scores real conversations all the time: builtin evaluators of AWS and all of your own. Each score costs a model call. The README has every field. | `object({...})` | `null` | No |
| `shared_with` | Roles of other accounts that may call this agent, by label. A runtime gets a policy. For a harness the module makes a role in this account that they assume, in caller_role_arn. Does not work with jwt. | `map(object({...}))` | `{}` | No |
| `encryption` | Key for the memory, own evaluators, own gateway and logs: customer_key uses kms_key_arn, aws_key uses a key of AWS. The agent itself takes no key. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key. Needed as soon as something is stored: memory, own evaluators, own gateway or logs. The key of a memory cannot be changed later. | `string` | `null` | No |
| `role` | Own role for the agent, in place of the one that the module makes. The README lists the rights that it needs. | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the agent, for example for tables or buckets that the code uses. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Permissions boundary for every role that the module makes. | `string` | `null` | No |
| `logs` | Logs that AWS sends to log groups of this module, off by default. types: application and usage (only runtime) and memory; empty takes all that fit. The agent always writes its own log group, see the README. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default. disabled turns off single alarms, thresholds changes their limits. The README lists the keys. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the harness or the runtime. | No |
| `arn` | ARN of the harness or the runtime. Callers use it in InvokeHarness or InvokeAgentRuntime. | No |
| `name` | Name of the agent, <application>_<environment>_<name> or agent_name. | No |
| `type` | harness or runtime. It says how to call the agent. | No |
| `runtime_arn` | ARN of the runtime. For a harness it is the runtime that AWS makes behind it. For a runtime target of ai/agentcore/gateway. | No |
| `role_arn` | ARN of the role of the agent. For the policy of a gateway, memory, key or bucket that the agent uses. | No |
| `invoke_policy_json` | Policy for the role of a caller: it may call this agent. For inline_policies of security/iam/role. Null with jwt. | No |
| `caller_role_arn` | Role that the roles in shared_with assume to call a harness. Null without shared_with and for a runtime, which they call directly. | No |
| `endpoint_arns` | Name of an endpoint to its ARN, with DEFAULT. For the policy of a caller that may use only one of them. | No |
| `memory_id` | ID of the memory that the module made. Null without it. For apps that read the memory. | No |
| `memory_arn` | ARN of the memory that the agent uses. Null without memory. For memory.existing of another agent. | No |
| `gateway_arn` | ARN of the own gateway. Null without it. For gateways of another agent. | No |
| `gateway_url` | Address of the own gateway for other MCP clients. Null without it. | No |
| `browser_arn` | ARN of the browser that the agent uses. Null without it. For browser.existing of another agent. | No |
| `code_interpreter_arn` | ARN of the code interpreter that the agent uses. Null without it. For code_interpreter.existing of another agent. | No |
| `alarm_arns` | Alarm key to its ARN, for a composite alarm. Empty when alarms are off. | No |

## Sandbox test

`tests/sandbox/integration.tftest.hcl` makes real resources and costs a little. It uses `us-east-1`; other Regions need another model. Before you run it:

- Access to `amazon.nova-micro-v1:0`, and Transaction Search turned on.
- Look after the run for log groups that start with `/aws/bedrock-agentcore/` and `agent_sbx` in the name, and for the KMS key, which AWS deletes after 7 days.

It checks what a mock cannot show: that AWS takes every policy and part, the ARNs of endpoints, and that a second plan is empty. The own code of the test is in `tests/sandbox/agent-code`.

Run it with `-verbose`: Terraform does not fail a test when a plan has changes, so read that each run with `has_no_change` in its name says "No changes".

**It does not call the agent.** Check the memory once by hand, with the minimal example and `memory = { strategies = { facts = { type = "semantic" } } }`: tell the agent a fact with an `actorId`, wait some minutes, and ask
for it in a new session with the same `actorId`. A right answer shows that the namespace with the ID of the strategy works.

```bash
cd modules/aws/ai/agentcore/agent
export AWS_PROFILE=<sandbox-profile>
export AWS_REGION=us-east-1
aws sts get-caller-identity
terraform init -test-directory=tests/sandbox
terraform test -test-directory=tests/sandbox -verbose
```

## AWS references

- [Harness](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/harness.html), its [tools](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/harness-tools.html) and [security](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/harness-security.html)
- [Runtime](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-how-it-works.html) and [its role](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-permissions.html)
- [Memory](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/memory.html) and [memory for other accounts](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/memory-cross-account-access.html)
- [Policies on resources](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/resource-based-policies.html)
- [Scores](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/evaluations.html) and [their role](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/evaluations-prerequisites.html)
