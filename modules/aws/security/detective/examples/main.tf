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
  alias  = "management"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::111122223333:role/terraform"
  }
}

provider "aws" {
  alias  = "partner"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::123456789012:role/terraform"
  }
}

module "detective_admin" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"
  providers = { aws = aws.management }

  application = "security"
  environment = "prod"
  name        = "graph"

  enabled                    = false
  delegated_admin_account_id = "444455556666"
}

module "detective" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "graph"
  tags        = { Team = "security" }

  auto_enable_new_accounts = true

  members = {
    "777788889999" = { email = "orders@example.com" }

    "123456789012" = {
      email      = "partner@example.com"
      message    = "Please accept, so that we can investigate findings together."
      send_email = true
    }
  }

  depends_on = [module.detective_admin]
}

module "detective_partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"
  providers = { aws = aws.partner }

  application = "partner"
  environment = "prod"
  name        = "graph"

  enabled                = false
  accept_invitation_from = { graph_arn = module.detective.arn }

  depends_on = [module.detective]
}
