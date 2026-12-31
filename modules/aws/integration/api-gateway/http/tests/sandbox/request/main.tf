terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "function_arn" {
  description = "Function of the helper function, which sends the request."
  type        = string
  nullable    = false
}

variable "requests" {
  description = "Label to address that is called: https:// with GET, or wss:// with one message."
  type = map(object({
    url     = string
    message = optional(string, "")
  }))
  nullable = false
}

resource "aws_lambda_invocation" "call" {
  for_each = var.requests

  function_name = var.function_arn
  input         = jsonencode({ call = each.value.url, message = each.value.message })
}

output "status" {
  description = "Label to the HTTP status of the answer. An open WebSocket connection is 101."
  value       = { for key, invocation in aws_lambda_invocation.call : key => jsondecode(invocation.result).status }
}

output "body" {
  description = "Label to the answer to the WebSocket message. Empty for HTTP."
  value       = { for key, invocation in aws_lambda_invocation.call : key => jsondecode(invocation.result).body }
}
