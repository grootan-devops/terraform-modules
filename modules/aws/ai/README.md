# AI modules

Models, agents and answers from your own documents, with Amazon Bedrock.

| Module | Service | What it does |
| --- | --- | --- |
| [`bedrock`](bedrock/README.md) | Bedrock | A guardrail that checks what goes in and out of AI models, and model profiles that show the cost of each app |
| [`knowledge-base`](knowledge-base/README.md) | Bedrock Knowledge Bases | Lets an app or AI agent find answers in your own documents: files in S3, SharePoint, Confluence, websites and others |
| [`agentcore/gateway`](agentcore/gateway/README.md) | Bedrock AgentCore | One address for all tools of your AI agents: functions, APIs, MCP servers, knowledge bases and web search, with rules for who may use what |
| [`agentcore/agent`](agentcore/agent/README.md) | Bedrock AgentCore | One AI agent, run by AWS or with your own code, with memory, a browser, a code sandbox, tools and scores for its answers |

## Which one

| You need | Take |
| --- | --- |
| To call a model from your code | `bedrock` for the guardrail and the costs. The rights are in its outputs |
| Answers from your own documents | `knowledge-base` |
| An assistant that thinks, remembers and uses tools | `agentcore/agent` |
| The same tools for several agents | `agentcore/gateway`, once for each environment |

## How they fit together

```mermaid
flowchart LR
  settings[account-settings/bedrock] -.->|allows the models once| bedrock
  files[storage/s3/standard] -->|arn| kb[knowledge-base]
  vectors[storage/s3/vector] -->|index_arns| kb
  bedrock -->|arn, model_arns| agent[agentcore/agent]
  kb -->|retrieve_policy_json| app[compute/lambda, compute/ecs]
  functions[compute/lambda] -->|arn| gateway[agentcore/gateway]
  gateway -->|arn| agent
  agent -->|invoke_policy_json| app
```

**Order:** `account-settings/bedrock` once, then `bedrock`, then `knowledge-base` and `agentcore/gateway`, then the agent, then the app.

## The same in every environment

Guardrail, tools and rights. An agent of dev uses only systems of dev. What differs: a cheaper model in dev, limits, and how long logs stay.
