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

module "inspector_admin" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/inspector?ref=<version>"
  providers = { aws = aws.management }

  application = "security"
  environment = "prod"
  name        = "scan"

  scan_types                 = []
  delegated_admin_account_id = "444455556666"
}

module "inspector" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/inspector?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "scan"
  tags        = { Team = "security" }

  scan_types             = ["EC2", "ECR", "LAMBDA", "LAMBDA_CODE"]
  new_account_scan_types = ["EC2", "ECR", "LAMBDA"]

  members = {
    "777788889999" = ["EC2", "ECR", "LAMBDA"]
    "123456789012" = ["ECR"]
  }

  filters = {
    critical = {
      description = "Critical, with a fix and a known exploit."
      match = {
        severity          = [{ value = "CRITICAL" }]
        fix_available     = [{ value = "YES" }]
        exploit_available = [{ value = "YES" }]
      }
    }

    sandbox-low = {
      suppress = true
      reason   = "Low findings in the sandbox are accepted."
      match = {
        aws_account_id = [{ value = "123456789012" }]
        severity       = [{ value = "LOW" }, { value = "INFORMATIONAL" }]
      }
    }

    old-openssl = {
      packages = [{ name = "openssl", version = "1.1.1" }]
    }
  }

  cis_scans = {
    servers = {
      instance_tags = { Environment = ["prod"], CisScan = ["yes"] }
      level         = 2
      every         = "month"
      on_weekdays   = ["SUNDAY"]
      time          = "02:30"
      time_zone     = "Europe/Berlin"
      accounts      = ["ALL_ACCOUNTS"]
    }

    security-account = { instance_tags = { CisScan = ["yes"] } }
  }

  depends_on = [module.inspector_admin]
}
