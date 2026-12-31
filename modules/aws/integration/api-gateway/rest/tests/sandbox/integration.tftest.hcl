provider "aws" {}

variables {
  application = "rest-sbx"
  environment = "dev"
  name        = "main"
  endpoint    = { type = "REGIONAL" }
}

run "mock_only" {
  state_key = "main"

  variables {
    routes = {
      "GET /"                 = { authorizer = "none", mock = { body = "{\"ok\":true}" } }
      "GET /deep/{id}/health" = { authorizer = "iam", mock = {} }
    }
  }

  assert {
    condition     = can(regex("^https://[a-z0-9]{10}\\.execute-api\\.", output.url))
    error_message = "AWS must publish the API without logs and without the role of the account."
  }
}

run "setup_functions" {
  state_key = "functions"

  module {
    source = "./tests/sandbox/backends"
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    name                    = "rest"
    deletion_window_in_days = 7

    service_principals = {
      logs = {
        service            = "logs.${run.setup_functions.region}.amazonaws.com"
        actions            = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        encryption_context = { "aws:logs:arn" = "arn:aws:logs:${run.setup_functions.region}:${run.setup_functions.account_id}:log-group:/aws/vendedlogs/api-gateway/rest-sbx-dev-main/rest-access" }
      }

      delivery = {
        service            = "logs.${run.setup_functions.region}.amazonaws.com"
        actions            = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        encryption_context = { "aws:logs:arn" = "arn:aws:logs:${run.setup_functions.region}:${run.setup_functions.account_id}:log-group:/aws/vendedlogs/api-gateway/rest-sbx-dev-main/rest-execution" }
      }
    }
  }
}

run "setup_account" {
  state_key = "account"

  module {
    source = "../../../account-settings/api-gateway"
  }
}

run "everything" {
  state_key = "main"

  variables {
    kms_key_arn = run.setup_kms.arn
    functions   = { main = { arn = run.setup_functions.function_arn } }

    authorizers = {
      users = { cognito = { user_pool_arns = [run.setup_functions.user_pool_arn] } }
      token = { jwt = { issuers = [{ issuer = run.setup_functions.issuer, audiences = ["orders"], claims = { token_use = "access" } }] } }
      code  = { lambda = { function = "main" } }
    }

    models = { Order = "{\"type\":\"object\",\"required\":[\"id\"]}" }
    cors   = { allow_origins = ["https://a.example.com", "https://b.example.com"] }

    routes = {
      "GET /"                 = { authorizer = "none", mock = { body = "{\"ok\":true}" }, throttling = { rate = 1, burst = 1 } }
      "GET /deep/{id}/health" = { authorizer = "iam", mock = {}, throttling = { rate = 2, burst = 2 } }
      "GET /users"            = { authorizer = "users", function = "main", api_key_required = true }
      "POST /token"           = { authorizer = "token", scopes = ["orders:write"], function = "main", body_model = "Order" }
      "GET /code"             = { authorizer = "code", function = "main", stream = true }
      "ANY /web/{proxy+}"     = { authorizer = "none", http = { url = "https://example.com/{proxy}" }, throttling = { rate = 3, burst = 3 } }
      "POST /queue"           = { authorizer = "none", sqs = { queue_arn = run.setup_functions.queue_arn } }
      "POST /event"           = { authorizer = "none", event_bus = { arn = run.setup_functions.event_bus_arn, source = "sandbox", detail_type = "Test" } }
    }

    access              = { principals = [run.setup_functions.account_id], ip_ranges = ["0.0.0.0/1"] }
    throttling          = { rate = 10, burst = 5 }
    usage_plans         = { free = { quota = { limit = 10, period = "DAY" }, api_key_ids = { one = run.setup_functions.api_key_id } } }
    documentation       = { version = "1" }
    backend_certificate = { create = true }
    binary_media_types  = ["*/*"]
    access_logs         = { create = true }
    execution_logs      = { create = true, level = "INFO" }
    xray_tracing        = true
    detailed_metrics    = true
  }

  assert {
    condition     = output.id == run.mock_only.id && output.version != run.mock_only.version
    error_message = "AWS must accept every kind of route, authorizer and the policy, in the same API."
  }
}

run "canary" {
  state_key = "main"

  variables {
    routes = { "GET /" = { authorizer = "none", mock = { body = "{\"ok\":\"new\"}" } } }
    canary = { percent_traffic = 10, stable_version = run.everything.version }
  }

  assert {
    condition     = output.id == run.everything.id && output.version != run.everything.version
    error_message = "AWS must keep the old version next to the new one, and remove everything else."
  }
}

run "canary_promoted" {
  state_key = "main"

  variables {
    routes = { "GET /" = { authorizer = "none", mock = { body = "{\"ok\":\"new\"}" } } }
  }

  assert {
    condition     = output.version == run.canary.version
    error_message = "The new version must reach everybody."
  }
}
