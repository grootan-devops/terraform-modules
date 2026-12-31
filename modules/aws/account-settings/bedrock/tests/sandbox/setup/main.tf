terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

resource "aws_bedrock_guardrail" "this" {
  name                      = "bedrockacct-sbx"
  blocked_input_messaging   = "Blocked by the sandbox test."
  blocked_outputs_messaging = "Blocked by the sandbox test."

  word_policy_config {
    words_config {
      text = "bedrockacct-sbx-blocked"
    }
  }

  tags = {
    Name = "bedrockacct-sbx"
  }
}

resource "aws_bedrock_guardrail_version" "this" {
  guardrail_arn = aws_bedrock_guardrail.this.guardrail_arn
}

output "account_id" {
  description = "Account of the test, for the key policy and bucket policy."
  type        = string
  value       = data.aws_caller_identity.current.account_id
}

output "region" {
  description = "Region of the test, for the key policy and bucket policy."
  type        = string
  value       = data.aws_region.current.region
}

output "guardrail_arn" {
  description = "Guardrail for enforced_guardrail.arn."
  type        = string
  value       = aws_bedrock_guardrail.this.guardrail_arn
}

output "guardrail_version" {
  description = "Published version for enforced_guardrail.version."
  type        = string
  value       = aws_bedrock_guardrail_version.this.version
}
