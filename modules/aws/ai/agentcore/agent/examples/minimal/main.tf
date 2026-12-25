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
  region = "eu-central-1"
}

module "support_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "support"
  model         = { id = "eu.anthropic.claude-sonnet-5-5" }
  system_prompt = "You answer questions about orders of the shop. Be short and friendly."
}
