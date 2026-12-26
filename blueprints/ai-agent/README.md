# AI agent blueprint

An assistant that answers from your own documents, remembers, and can use your functions as tools. AWS runs it: you write a prompt and no
server. A guardrail checks what goes in and out. **You pay for each question, and almost nothing while nobody asks.**

```mermaid
flowchart LR
  app((Your app)) -->|invoke_policy_json| agent
  subgraph run[app layer]
    agent["ai/agentcore/agent"] --> model["ai/bedrock: guardrail, model profile"]
    agent --> tools["its gateway with tools"]
  end
  subgraph data[data layer]
    documents["storage/s3/standard: documents"] --> knowledge["ai/knowledge-base"]
    topic["integration/sns: alarms"]
  end
  tools --> knowledge
  tools --> functions["compute/lambda: your functions"]
```

Each layer has its own KMS key and its own state.

## Start

You need an AWS account, with access to the model in
[`account-settings/bedrock`](../../modules/aws/account-settings/bedrock/README.md), once for each account.

1. Make the project with [`new.py`](../new.py), and set the values that it lists. The prompt and the tools are in `project.hcl`: they are
   the same everywhere. The profile in `model` must exist in your Region: see "Supported inference profiles" in the Bedrock guide.
2. `cd envs/dev/data && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account.
3. Copy documents into the bucket of the output `documents_bucket_name`, and start the first sync by hand: see
   [`ai/knowledge-base`](../../modules/aws/ai/knowledge-base/README.md).
4. `cd ../app && terragrunt apply`.
5. Give your app the output `invoke_policy_json` in `inline_policies`, and call the agent with `agent_arn`. For an app with a login take
   the blueprint [`serverless-api`](../serverless-api/README.md) or [`web-app`](../web-app/README.md).

## Tools

Add your functions to `tools` in `project.hcl`, each with a description and the fields that it takes. **The function decides what is
allowed, not the prompt.** Let it ask a person before it pays, deletes or sends something.

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl),
[prod](envs/prod/env.hcl). That is the model (a cheaper one in dev), steps for one answer, how long it remembers, how often documents are
read, how long logs stay, traces and alarms. **The same everywhere:** prompt, guardrail, tools, encryption and rights.

**Never use documents or conversations of prod in another environment**, and let an agent of dev call only functions of dev.

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers.
