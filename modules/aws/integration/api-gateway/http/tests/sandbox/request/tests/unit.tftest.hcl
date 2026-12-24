mock_provider "aws" {
  mock_resource "aws_lambda_invocation" {
    defaults = { result = "{\"status\":101,\"body\":\"ok\"}" }
  }
}

variables {
  function_arn = "arn:aws:lambda:us-east-1:111122223333:function:http-sbx"
  requests     = { ask = { url = "wss://api.example.com/live", message = "hello" } }
}

run "request" {
  command = apply

  assert {
    condition     = output.status == { ask = 101 } && output.body == { ask = "ok" } && jsondecode(aws_lambda_invocation.call["ask"].input) == { call = "wss://api.example.com/live", message = "hello" }
    error_message = "The helper returns the status and the answer."
  }
}
