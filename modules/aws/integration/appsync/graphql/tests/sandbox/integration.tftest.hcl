provider "aws" {
  region = "us-east-1"
}

variables {
  application = "appsync-sbx"
  environment = "dev"
  name        = "main"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    name                    = "graphql"
    deletion_window_in_days = 7
    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:log-group:/aws/appsync/apis/*"] }]
      }
    }
  }
}

run "setup_backend" {
  state_key = "backend"

  module {
    source = "./tests/sandbox/backend"
  }
}

run "private" {
  state_key = "private"

  variables {
    name   = "private"
    schema = "type Query { hello: String }"
  }

  assert {
    condition     = startswith(output.arn, "arn:aws:appsync:us-east-1:") && startswith(output.url, "https://")
    error_message = "AWS must create a private API."
  }
}

run "full" {
  variables {
    public_access        = true
    query_depth_limit    = 5
    resolver_count_limit = 100
    xray_tracing         = true
    enhanced_metrics     = ["resolvers", "operations"]
    kms_key_arn          = run.setup_kms.arn
    api_logs             = { create = true }
    alarms               = { create = true, thresholds = { client_errors = 100 } }

    authentication = [
      { type = "iam" },
      { type = "api_key" },
      { type = "lambda", function_arn = run.setup_backend.function_arn },
    ]

    schema = <<-EOT
      type Item {
        id: ID!
      }

      type Query {
        getItem(id: ID!): Item
        hello: String
      }

      type Mutation {
        saveItem(id: ID!): Item
      }
    EOT

    data_sources = {
      items = { dynamodb = { table_arn = run.setup_backend.table_arn } }
      check = { lambda = { function_arn = run.setup_backend.function_arn } }
      bus   = { eventbridge = { event_bus_arn = "arn:aws:events:us-east-1:${split(":", run.setup_kms.arn)[4]}:event-bus/default" } }
      model = { bedrock = { model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-lite-v1:0"] } }
      code  = { none = true }
    }

    functions = {
      check = { data_source = "check" }
      save  = { data_source = "code", code = "export function request(ctx) { return { payload: ctx.args }; } export function response(ctx) { return ctx.result; }" }
    }

    resolvers = {
      "Query.getItem"     = { data_source = "check" }
      "Query.hello"       = { data_source = "code", code = "export function request(ctx) { return { payload: ctx.args }; } export function response(ctx) { return ctx.result; }" }
      "Mutation.saveItem" = { functions = ["check", "save"] }
    }
  }

  assert {
    condition     = startswith(output.realtime_url, "wss://") && length(output.data_source_role_arns) == 4 && length(output.alarm_arns) == 5
    error_message = "AWS must accept the roles, the data sources, the resolvers and the alarms."
  }

  assert {
    condition     = length(aws_appsync_resolver.this["Mutation.saveItem"].pipeline_config[0].functions) == 2 && startswith(aws_appsync_resolver.this["Mutation.saveItem"].arn, output.arn)
    error_message = "AWS must accept the code that the module writes for a pipeline."
  }
}

run "less" {
  variables {
    public_access  = true
    authentication = [{ type = "iam" }]

    schema = <<-EOT
      type Item {
        id: ID!
      }

      type Query {
        getItem(id: ID!): Item
        hello: String
      }

      type Mutation {
        saveItem(id: ID!): Item
      }
    EOT

    data_sources = { code = { none = true } }
    functions    = { save = { data_source = "code", code = "export function request(ctx) { return { payload: ctx.args }; } export function response(ctx) { return ctx.result; }" } }
    resolvers    = { "Mutation.saveItem" = { functions = ["save"] } }
  }

  assert {
    condition     = output.id == run.full.id && length(aws_appsync_function.this) == 1 && length(output.data_source_role_arns) == 0
    error_message = "A function, data sources, logs and metrics must go in one step, and the API must stay."
  }

  assert {
    condition     = length(aws_appsync_graphql_api.this.enhanced_metrics_config) == 0 && length(aws_appsync_graphql_api.this.log_config) == 0 && !aws_appsync_graphql_api.this.xray_enabled
    error_message = "AWS must have turned off the metrics, logs and traces."
  }
}

run "no_change" {
  command = plan

  variables {
    public_access  = true
    authentication = [{ type = "iam" }]

    schema = <<-EOT
      type Item {
        id: ID!
      }

      type Query {
        getItem(id: ID!): Item
        hello: String
      }

      type Mutation {
        saveItem(id: ID!): Item
      }
    EOT

    data_sources = { code = { none = true } }
    functions    = { save = { data_source = "code", code = "export function request(ctx) { return { payload: ctx.args }; } export function response(ctx) { return ctx.result; }" } }
    resolvers    = { "Mutation.saveItem" = { functions = ["save"] } }
  }

  assert {
    condition     = output.id == run.less.id
    error_message = "A second plan must keep the API."
  }
}

run "merged" {
  state_key = "merged"

  variables {
    name          = "merged"
    public_access = true
    merged_api    = { sources = { main = { api_arn = run.less.ready_arn } } }
  }

  assert {
    condition     = length(aws_appsync_source_api_association.this["main"].association_id) > 0
    error_message = "AWS must join the API with the role of the module."
  }
}
