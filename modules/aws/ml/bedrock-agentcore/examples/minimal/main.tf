terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# An agent on one Bedrock model: managed memory encrypted with an existing key, no tools, no guardrail.
module "agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ml/bedrock-agentcore?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "assistant"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  system_prompt = "You are a helpful shop assistant."

  model = {
    id          = "amazon.nova-pro-v1:0"
    invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
  }
}

output "agent_arn" {
  value = module.agent.arn
}

output "invoke_policy_json" {
  value = module.agent.invoke_policy_json
}
