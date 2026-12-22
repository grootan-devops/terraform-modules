# Sandbox integration tests. They apply real resources in a sandbox account and destroy them afterwards.
# Run only on a schedule or label:
#   terraform test -test-directory=tests/sandbox \
#     -var kms_key_arn=<symmetric CMK ARN in the sandbox Region> \
#     -var sandbox_lambda_invoke_arn=<invoke ARN of a test Lambda function in the same account and Region>
# The key policy must hold statements K1 to K3 from the README for /aws/apigateway/sbx-dev-<name>.
# Open questions these runs answer: O5 (WebSocket execution logging without aws_api_gateway_account),
# O6 (access-log delivery to a CMK-encrypted log group without a resource policy), O7 (Lambda permission
# with <api-id>/*). mTLS from a KMS-encrypted bucket (O8) and VPC link create, inactive and replace need
# extra sandbox fixtures (truststore object, ALB) and are run by hand.

provider "aws" {}

variables {
  application = "sbx"
  environment = "dev"
}

run "http_api_with_access_logs" {
  command = apply

  variables {
    name = "apigw-http"
    integrations = {
      handler = { lambda = { invoke_arn = var.sandbox_lambda_invoke_arn } }
    }
    routes = {
      health = { route_key = "GET /health", integration = "handler", authorization = { type = "AWS_IAM" } }
    }
  }

  assert {
    condition     = startswith(output.endpoint, "https://") && output.access_log_group_name == "/aws/apigateway/sbx-dev-apigw-http"
    error_message = "The HTTP API must have an https endpoint and the module's access-log group."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn must read back the caller's key."
  }
}

run "websocket_api_with_execution_logging" {
  command = apply

  variables {
    name = "apigw-ws"
    api = {
      protocol_type              = "WEBSOCKET"
      route_selection_expression = "$request.body.action"
    }
    integrations = {
      handler = { lambda = { invoke_arn = var.sandbox_lambda_invoke_arn } }
    }
    routes = {
      connect    = { route_key = "$connect", integration = "handler", authorization = { type = "AWS_IAM" } }
      disconnect = { route_key = "$disconnect", integration = "handler", authorization = { type = "NONE" } }
      default    = { route_key = "$default", integration = "handler", authorization = { type = "NONE" } }
    }
    stages = {
      live = { websocket = { logging_level = "ERROR" } }
    }
  }

  assert {
    condition     = startswith(output.endpoint, "wss://") && length(output.stage_arns) == 1
    error_message = "The WebSocket API must have a wss endpoint and one stage."
  }
}
