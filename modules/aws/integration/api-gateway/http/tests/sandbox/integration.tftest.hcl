provider "aws" {
  region = "us-east-1"
}

variables {
  application = "http-sbx"
  environment = "dev"
  name        = "main"
}

run "setup_function" {
  state_key = "function"

  module {
    source = "./tests/sandbox/function"
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:${split(":", run.setup_function.arn)[4]}:*"] }]
      }
    }
  }
}

run "setup_queue" {
  state_key = "queue"

  module {
    source = "../../sqs"
  }

  variables {
    name        = "jobs"
    kms_key_arn = run.setup_kms.arn
  }
}

run "http" {
  variables {
    kms_key_arn      = run.setup_kms.arn
    access_logs      = { create = true }
    detailed_metrics = true
    ip_address_type  = "dualstack"
    cors             = { allow_origins = ["https://www.example.com"], allow_credentials = true }
    alarms           = { create = true, thresholds = { client_errors = 100, requests = 100000 } }

    authorizers = {
      function = { lambda = { arn = run.setup_function.arn, cache_seconds = 60 } }
      users    = { jwt = { issuer = "https://accounts.google.com", audiences = ["sandbox"] } }
    }

    routes = {
      "GET /orders/{id}" = { lambda = { arn = run.setup_function.arn }, authorizer = "none", throttling = { rate = 5, burst = 10 } }
      "GET /checked"     = { lambda = { arn = run.setup_function.arn }, authorizer = "function" }
      "GET /signed"      = { lambda = { arn = run.setup_function.arn }, authorizer = "iam" }
      "GET /users"       = { lambda = { arn = run.setup_function.arn }, authorizer = "users", scopes = ["read"] }
      "GET /site"        = { url = "https://aws.amazon.com/robots.txt", method = "GET", authorizer = "none" }

      "GET /queue" = {
        authorizer  = "none"
        aws_service = { action = "sqs:SendMessage", arn = run.setup_queue.arn, parameters = { MessageBody = "test" }, kms_key_arn = run.setup_kms.arn }
      }

      "POST /event" = {
        authorizer  = "iam"
        aws_service = { action = "events:PutEvents", arn = "arn:aws:events:us-east-1:${split(":", run.setup_function.arn)[4]}:event-bus/default", parameters = { Detail = "$request.body", DetailType = "test", Source = "sandbox" } }
      }
    }
  }

  assert {
    condition     = startswith(output.url, "https://${output.id}.execute-api.us-east-1.") && length(output.alarm_arns) == 4 && length(aws_apigatewayv2_route.this) == 7
    error_message = "AWS must accept every kind of route, the logs and the alarms."
  }
}

run "requests" {
  state_key = "requests"

  module {
    source = "./tests/sandbox/request"
  }

  variables {
    function_arn = run.setup_function.arn

    requests = {
      function = { url = "${run.http.url}/orders/1" }
      checked  = { url = "${run.http.url}/checked" }
      signed   = { url = "${run.http.url}/signed" }
      users    = { url = "${run.http.url}/users" }
      queue    = { url = "${run.http.url}/queue" }
      missing  = { url = "${run.http.url}/missing" }
    }
  }

  assert {
    condition     = output.status == { function = 200, checked = 200, signed = 403, users = 401, queue = 200, missing = 404 }
    error_message = "The open routes must answer, also with a path variable and a queue, and the others must refuse."
  }
}

run "http_small_plan" {
  command = plan

  variables {
    routes = {
      "GET /orders/{id}" = { lambda = { arn = run.setup_function.arn }, authorizer = "none" }
    }
  }

  assert {
    condition     = output.id == run.http.id
    error_message = "The API must stay when routes, checks, logs and CORS go."
  }
}

run "http_small" {
  variables {
    routes = {
      "GET /orders/{id}" = { lambda = { arn = run.setup_function.arn }, authorizer = "none" }
    }
  }

  assert {
    condition     = output.id == run.http.id && length(aws_apigatewayv2_route.this) == 1 && output.role_arn == null
    error_message = "Everything optional must go without an error, and the API must stay."
  }
}

run "websocket" {
  state_key = "websocket"

  variables {
    name     = "chat"
    protocol = "WEBSOCKET"

    authorizers = {
      function = { lambda = { arn = run.setup_function.arn, sources = ["querystring.token"] } }
    }

    routes = {
      "$connect" = { mock = true, authorizer = "function" }
      "$default" = { mock = true, reply = true, response_template = "{\"error\":\"unknown\"}" }
      "ask"      = { lambda = { arn = run.setup_function.arn }, reply = true, message_schema = "{\"$schema\":\"http://json-schema.org/draft-04/schema#\",\"type\":\"object\"}", throttling = { rate = 5, burst = 10 } }
      "old"      = { lambda = { arn = run.setup_function.arn }, reply = true }

      "event" = {
        aws_service = { action = "events:PutEvents", arn = "arn:aws:events:us-east-1:${split(":", run.setup_function.arn)[4]}:event-bus/default", body_template = "{\"Entries\":[]}" }
      }
    }
  }

  assert {
    condition     = startswith(output.url, "wss://") && startswith(output.send_url, "https://") && aws_apigatewayv2_stage.this.auto_deploy
    error_message = "AWS must accept every kind of WebSocket route, and a stage that deploys by itself."
  }
}

run "messages" {
  state_key = "messages"

  module {
    source = "./tests/sandbox/request"
  }

  variables {
    function_arn = run.setup_function.arn

    requests = {
      ask     = { url = "${run.websocket.url}?token=a", message = "{\"action\":\"ask\"}" }
      old     = { url = "${run.websocket.url}?token=a", message = "{\"action\":\"old\"}" }
      refused = { url = run.websocket.url, message = "{}" }
    }
  }

  assert {
    condition     = output.body["ask"] == "ok" && output.body["old"] == "ok" && output.status["refused"] == 401
    error_message = "Both routes must answer, and a client without a token must not connect."
  }
}

run "websocket_route_removed" {
  state_key = "websocket"

  variables {
    name     = "chat"
    protocol = "WEBSOCKET"

    authorizers = {
      function = { lambda = { arn = run.setup_function.arn, sources = ["querystring.token"] } }
    }

    routes = {
      "$connect" = { mock = true, authorizer = "function" }
      "$default" = { mock = true, reply = true, response_template = "{\"error\":\"unknown\"}" }
      "ask"      = { lambda = { arn = run.setup_function.arn }, reply = true, message_schema = "{\"$schema\":\"http://json-schema.org/draft-04/schema#\",\"type\":\"object\"}", throttling = { rate = 5, burst = 10 } }

      "event" = {
        aws_service = { action = "events:PutEvents", arn = "arn:aws:events:us-east-1:${split(":", run.setup_function.arn)[4]}:event-bus/default", body_template = "{\"Entries\":[]}" }
      }
    }
  }

  assert {
    condition     = output.id == run.websocket.id && length(aws_apigatewayv2_route.this) == 4
    error_message = "The API must stay when a route goes."
  }
}

run "messages_after_removal" {
  state_key = "messages-after-removal"

  module {
    source = "./tests/sandbox/request"
  }

  variables {
    function_arn = run.setup_function.arn

    requests = {
      ask     = { url = "${run.websocket_route_removed.url}?token=a", message = "{\"action\":\"ask\"}" }
      old     = { url = "${run.websocket_route_removed.url}?token=a", message = "{\"action\":\"old\"}" }
      refused = { url = run.websocket_route_removed.url, message = "{}" }
    }
  }

  assert {
    condition     = output.body["ask"] == "ok" && can(regex("unknown", output.body["old"])) && output.status["refused"] == 401
    error_message = "A removed route must not answer any more: the message goes to $default."
  }
}
