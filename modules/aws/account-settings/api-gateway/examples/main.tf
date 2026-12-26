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

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

module "api_gateway_account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/api-gateway?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "main"
  tags        = { Team = "platform" }

  managed_policy_arns      = []
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
}

module "api_gateway_account_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/api-gateway?ref=<version>"
  providers = { aws = aws.ireland }

  application = "platform"
  environment = "prod"
  name        = "main"

  role = { arn = module.api_gateway_account.role_arn }
}

module "orders_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/rest?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  encryption  = "aws_key"

  routes = {
    "GET /health" = { authorizer = "none", mock = { body = "{\"ok\":true}" } }
  }

  endpoint = { type = "REGIONAL" }

  access_logs    = { create = true }
  execution_logs = { create = true }

  depends_on = [module.api_gateway_account]
}
