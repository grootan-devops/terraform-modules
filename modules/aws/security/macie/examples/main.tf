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
  region = "eu-west-1"
}

provider "aws" {
  alias  = "management"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "partner"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::777788889999:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "personal-data"
  service_principals = {
    macie = {
      service         = "macie.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Encrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-personal-data" }
    }
  }
}

module "results" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "macie-results"
  kms_key_arn = module.kms.arn

  policy_statements = module.macie.bucket_policy_statements
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "personal-data"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "macie_admin" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/macie?ref=<version>"
  providers = { aws = aws.management }

  application                = "shop"
  environment                = "prod"
  name                       = "main"
  enabled                    = false
  delegated_admin_account_id = "111122223333"
}

module "macie" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/macie?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "main"
  tags           = { Team = "security" }
  update_minutes = 60
  results_export = { bucket_name = module.results.ready.name, kms_key_arn = module.kms.arn, prefix = "macie" }

  data_identifiers = {
    customer-number = {
      regex        = "SHOP-[0-9]{8}"
      description  = "Our customer number"
      keywords     = ["customer", "account"]
      ignore_words = ["SHOP-00000000"]
    }
  }

  jobs = {
    uploads = {
      description     = "New uploads, every week"
      buckets         = ["shop-prod-uploads"]
      every           = "week"
      on_weekday      = "SUNDAY"
      skip_extensions = ["png", "jpg"]
      identifiers     = ["customer-number"]
    }

    tagged = {
      bucket_tags    = { Data = "unknown" }
      every          = "month"
      sample_percent = 20
    }

    public = {
      bucket_access    = ["public"]
      bucket_sharing   = ["external"]
      bucket_accounts  = ["111122223333", "555566667777"]
      skip_buckets     = ["shop-prod-website"]
      skip_object_tags = { Kind = "marketing" }
      every            = "month"
      on_day           = 15
    }
  }

  filters = {
    test-data = {
      archive  = true
      criteria = { "resourcesAffected.s3Bucket.name" = { eq = ["shop-prod-test-data"] } }
    }
  }

  organization = { auto_enable = true }

  members = {
    orders  = { account_id = "555566667777", email = "orders@example.com" }
    partner = { account_id = "777788889999", email = "partner@example.com", invite = true, message = "Please accept, so that we can look for personal data together." }
  }

  alerts = { security = { sns_topic_arn = module.alerts.arn } }

  depends_on = [module.macie_admin]
}

module "macie_partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/macie?ref=<version>"
  providers = { aws = aws.partner }

  application            = "partner"
  environment            = "prod"
  name                   = "main"
  accept_invitation_from = "111122223333"

  depends_on = [module.macie]
}
