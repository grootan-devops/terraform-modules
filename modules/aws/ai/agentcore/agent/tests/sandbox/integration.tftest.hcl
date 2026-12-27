provider "aws" {
  region = "us-east-1"
}

variables {
  application   = "agent-sbx"
  environment   = "dev"
  name          = "it"
  model         = { id = "amazon.nova-micro-v1:0" }
  system_prompt = "Answer with one word."
}

run "setup_key" {
  state_key = "key"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com", "delivery.logs.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*"] }]
      }

      evaluation = {
        principals = { Service = ["bedrock-agentcore.amazonaws.com"] }
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:bedrock-agentcore:us-east-1:*:evaluator/*"] }]
      }
    }
  }
}

run "setup_caller" {
  state_key = "caller"

  module {
    source = "../../../security/iam/role"
  }

  variables {
    name             = "caller"
    trusted_services = ["lambda.amazonaws.com"]
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../../storage/s3/standard"
  }

  variables {
    name          = "files"
    encryption    = "aws_key"
    force_destroy = true
  }
}

run "setup_code" {
  state_key = "code"

  module {
    source = "./tests/sandbox/agent-code"
  }

  variables {
    bucket = run.setup_bucket.id
  }
}

run "smallest_harness" {
  assert {
    condition     = can(regex("^agent_sbx_dev_it-[a-zA-Z0-9]{10}$", output.id)) && can(regex(":runtime/harness_agent_sbx_dev_it-", output.runtime_arn))
    error_message = "AWS must make a harness and the runtime behind it. Got ${output.id} and ${coalesce(output.runtime_arn, "null")}."
  }
}

run "smallest_harness_has_no_change" {
  command = plan

  assert {
    condition     = output.id == run.smallest_harness.id && aws_bedrockagentcore_harness.this[0].max_tokens == null
    error_message = "A second plan must not change the harness."
  }
}

run "harness_with_parts" {
  variables {
    kms_key_arn      = run.setup_key.arn
    tools            = { builtin = ["todo_write"], gateway = ["docs___*"] }
    gateway          = { targets = { docs = { mcp_server = { url = "https://knowledge-mcp.global.api.aws" }, login = { type = "none" } } } }
    mcp_servers      = { aws = { url = "https://knowledge-mcp.global.api.aws" } }
    functions        = { approve = { description = "Ask a person", parameters = "{\"type\":\"object\",\"properties\":{\"text\":{\"type\":\"string\"}}}" } }
    skills           = { aws = ["core-skills/*"] }
    browser          = { recording = { bucket = run.setup_bucket.id } }
    code_interpreter = {}
    endpoints        = { live = {} }
    shared_with      = { caller = { role_arn = run.setup_caller.arn } }
    logs             = { create = true }
    alarms           = { create = true }
    inline_policies  = { read-files = run.setup_bucket.reader_policy_json }

    memory = {
      retention_days = 7
      messages       = 10
      search         = "facts"
      model          = { id = "amazon.nova-micro-v1:0" }
      shared_with    = { caller = { role_arn = run.setup_caller.arn, write = true } }

      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary", prompts = { consolidation = "Write one sentence about the conversation." } }
        cases    = { type = "episodic" }
      }
    }

    evaluation = {
      evaluators = {
        polite = {
          instructions = "Read {context}. Was the answer polite?"
          model        = { id = "amazon.nova-micro-v1:0", max_tokens = 256, temperature = 0, top_p = 0.9 }
          ratings      = { yes = { definition = "Polite", value = 1 }, no = { definition = "Rude", value = 0 } }
        }
      }

      online = {
        enabled          = false
        builtin          = ["Builtin.Helpfulness"]
        sampling_percent = 1

        filters = [
          { key = "environment", text = "dev" },
          { key = "turns", operator = "GreaterThan", number = 2 },
          { key = "test", operator = "NotEquals", flag = true },
        ]
      }
    }
  }

  assert {
    condition     = can(regex(":memory/agent_sbx_dev_it-[a-zA-Z0-9]{10}$", output.memory_arn)) && can(regex(":gateway/", output.gateway_arn)) && can(regex(":browser-custom/", output.browser_arn))
    error_message = "AWS must make the memory, the gateway and the browser."
  }

  assert {
    condition     = can(jsondecode(aws_cloudcontrolapi_resource.endpoint["live"].properties).LiveVersion) && jsondecode(aws_cloudcontrolapi_resource.endpoint["live"].properties).Arn == output.endpoint_arns["live"]
    error_message = "The endpoint must have the ARN of the module. Got ${aws_cloudcontrolapi_resource.endpoint["live"].properties}."
  }

  assert {
    condition     = output.caller_role_arn != null && aws_bedrockagentcore_online_evaluation_config.this[0].execution_status == "DISABLED"
    error_message = "The role for other accounts and the paused scores must exist."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].messages_count == 10 && length(aws_bedrockagentcore_online_evaluation_config.this[0].rule[0].filter) == 3 && can(regex(":evaluator/", aws_bedrockagentcore_evaluator.this["polite"].evaluator_arn))
    error_message = "AWS must keep the number of messages and the three filters, and take the settings of the model that scores."
  }
}

run "harness_with_parts_has_no_change" {
  command = plan

  variables {
    kms_key_arn      = run.setup_key.arn
    tools            = { builtin = ["todo_write"], gateway = ["docs___*"] }
    gateway          = { targets = { docs = { mcp_server = { url = "https://knowledge-mcp.global.api.aws" }, login = { type = "none" } } } }
    mcp_servers      = { aws = { url = "https://knowledge-mcp.global.api.aws" } }
    functions        = { approve = { description = "Ask a person", parameters = "{\"type\":\"object\",\"properties\":{\"text\":{\"type\":\"string\"}}}" } }
    skills           = { aws = ["core-skills/*"] }
    browser          = { recording = { bucket = run.setup_bucket.id } }
    code_interpreter = {}
    endpoints        = { live = {} }
    shared_with      = { caller = { role_arn = run.setup_caller.arn } }
    logs             = { create = true }
    alarms           = { create = true }
    inline_policies  = { read-files = run.setup_bucket.reader_policy_json }

    memory = {
      retention_days = 7
      messages       = 10
      search         = "facts"
      model          = { id = "amazon.nova-micro-v1:0" }
      shared_with    = { caller = { role_arn = run.setup_caller.arn, write = true } }

      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary", prompts = { consolidation = "Write one sentence about the conversation." } }
        cases    = { type = "episodic" }
      }
    }

    evaluation = {
      evaluators = {
        polite = {
          instructions = "Read {context}. Was the answer polite?"
          model        = { id = "amazon.nova-micro-v1:0", max_tokens = 256, temperature = 0, top_p = 0.9 }
          ratings      = { yes = { definition = "Polite", value = 1 }, no = { definition = "Rude", value = 0 } }
        }
      }

      online = {
        enabled          = false
        builtin          = ["Builtin.Helpfulness"]
        sampling_percent = 1

        filters = [
          { key = "environment", text = "dev" },
          { key = "turns", operator = "GreaterThan", number = 2 },
          { key = "test", operator = "NotEquals", flag = true },
        ]
      }
    }
  }

  assert {
    condition     = output.id == run.harness_with_parts.id && output.memory_id == run.harness_with_parts.memory_id && output.gateway_arn == run.harness_with_parts.gateway_arn
    error_message = "A second plan must not change the agent, the memory or the gateway."
  }
}

run "harness_with_two_strategies" {
  state_key = "two"

  variables {
    name       = "two"
    encryption = "aws_key"
    memory = {
      retention_days = 7
      search         = "facts"
      model          = { id = "amazon.nova-micro-v1:0" }

      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary", prompts = { consolidation = "Write one sentence about the conversation." } }
      }
    }
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config) == 1 && length(aws_bedrockagentcore_memory_strategy.this) == 2
    error_message = "AWS must take the one strategy to search and add no other one."
  }
}

run "harness_with_two_strategies_has_no_change" {
  command   = plan
  state_key = "two"

  plan_options {
    mode = refresh-only
  }

  variables {
    name       = "two"
    encryption = "aws_key"
    memory = {
      retention_days = 7
      search         = "facts"
      model          = { id = "amazon.nova-micro-v1:0" }

      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary", prompts = { consolidation = "Write one sentence about the conversation." } }
      }
    }
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config) == 1 && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].map_block_key == "/strategies/${aws_bedrockagentcore_memory_strategy.this["facts"].memory_strategy_id}/actors/{actorId}/" && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].top_k == 10 && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].relevance_score == 0.25
    error_message = "AWS must keep the entry as it was sent. Got ${jsonencode(aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config)}."
  }
}

run "own_prompts_removed" {
  state_key = "two"

  variables {
    name       = "two"
    encryption = "aws_key"
    memory     = { retention_days = 7, strategies = { facts = { type = "semantic" } } }
  }

  assert {
    condition     = output.id == run.harness_with_two_strategies.id && output.memory_id == run.harness_with_two_strategies.memory_id && length(aws_bedrockagentcore_memory_strategy.this) == 1
    error_message = "Removing a strategy must keep the harness and the memory."
  }
}

run "own_prompts_removed_has_no_change" {
  command   = plan
  state_key = "two"

  plan_options {
    mode = refresh-only
  }

  variables {
    name       = "two"
    encryption = "aws_key"
    memory     = { retention_days = 7, strategies = { facts = { type = "semantic" } } }
  }

  assert {
    condition     = aws_bedrockagentcore_memory.this[0].memory_execution_role_arn == null
    error_message = "AWS keeps the old role of the memory, so every plan shows a change. Got ${coalesce(aws_bedrockagentcore_memory.this[0].memory_execution_role_arn, "null")}."
  }
}

run "runtime_from_code" {
  state_key = "runtime"

  variables {
    name          = "rt"
    type          = "runtime"
    system_prompt = null
    runtime       = { code = { bucket = run.setup_bucket.id, prefix = run.setup_code.key, entry_point = ["main.py"], runtime = "PYTHON_3_14" } }
    encryption    = "aws_key"
    memory        = {}
    logs          = { create = true }
    endpoints     = { live = { version = 1 } }
    shared_with   = { caller = { role_arn = run.setup_caller.arn } }
    evaluation    = { online = { enabled = false, builtin = ["Builtin.Helpfulness"], log_group_names = ["aws/spans"], service_name = "own-app.sandbox" } }
  }

  assert {
    condition     = can(regex(":runtime/agent_sbx_dev_rt-[a-zA-Z0-9]{10}$", output.arn)) && length(aws_bedrockagentcore_resource_policy.agent) == 3
    error_message = "AWS must take the code and the policies on the runtime and both endpoints, also on DEFAULT."
  }

  assert {
    condition     = output.endpoint_arns["live"] == replace(output.endpoint_arns["DEFAULT"], "/DEFAULT$/", "live")
    error_message = "The ARN of DEFAULT must have the same form as the ARN that AWS gives. Got ${output.endpoint_arns["live"]}."
  }

  assert {
    condition     = startswith(aws_bedrockagentcore_online_evaluation_config.this[0].online_evaluation_config_arn, "arn:") && aws_bedrockagentcore_online_evaluation_config.this[0].execution_status == "DISABLED"
    error_message = "AWS must take scores for the traces of an own app."
  }
}

run "runtime_has_no_change" {
  command   = plan
  state_key = "runtime"

  variables {
    name          = "rt"
    type          = "runtime"
    system_prompt = null
    runtime       = { code = { bucket = run.setup_bucket.id, prefix = run.setup_code.key, entry_point = ["main.py"], runtime = "PYTHON_3_14" } }
    encryption    = "aws_key"
    memory        = {}
    logs          = { create = true }
    endpoints     = { live = { version = 1 } }
    shared_with   = { caller = { role_arn = run.setup_caller.arn } }
    evaluation    = { online = { enabled = false, builtin = ["Builtin.Helpfulness"], log_group_names = ["aws/spans"], service_name = "own-app.sandbox" } }
  }

  assert {
    condition     = output.arn == run.runtime_from_code.arn && aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_version == "1"
    error_message = "A second plan must not make a new version."
  }
}
