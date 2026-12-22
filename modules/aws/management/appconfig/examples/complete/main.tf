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

# Configuration lives in SSM Parameter Store (management/ssm). The AppConfig profile
# reads it through a retrieval role the caller creates. Placeholder ARNs are shown.
module "ssm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/ssm?ref=<version>"

  application = "shop"
  environment = "prod"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  parameters = {
    "checkout/limits" = { type = "String", value = "{\"maxItems\":50}" }
  }
}

module "appconfig" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/appconfig?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "checkout"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  environments = {
    prod = {
      description = "Production checkout"
      monitors = [{
        alarm_arn      = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-prod-checkout-errors"
        alarm_role_arn = "arn:aws:iam::111122223333:role/shop-prod-appconfig-alarm"
      }]
    }
  }

  profiles = {
    limits = {
      description        = "Checkout limits from SSM"
      ssm_parameter_name = module.ssm.parameter_names["checkout/limits"]
      retrieval_role_arn = "arn:aws:iam::111122223333:role/shop-prod-appconfig-retrieval"
      validators = [{
        type    = "JSON_SCHEMA"
        content = jsonencode({ type = "object", required = ["maxItems"] })
      }]
    }
    flags = {
      type = "AWS.AppConfig.FeatureFlags"
      hosted = {
        content = jsonencode({
          version = "1"
          flags   = { new-checkout = { enabled = true } }
          values  = {}
        })
      }
    }
  }

  strategies = {
    canary = {
      deployment_duration_in_minutes = 20
      growth_factor                  = 10
      growth_type                    = "LINEAR"
      final_bake_time_in_minutes     = 10
      description                    = "10 percent every 2 minutes, then bake"
    }
  }

  deployments = {
    limits-prod = {
      environment           = "prod"
      profile               = "limits"
      strategy              = "canary"
      configuration_version = "1"
    }
    flags-prod = {
      environment = "prod"
      profile     = "flags"
      strategy    = "AppConfig.AllAtOnce"
    }
  }

  tags = {
    CostCenter = "checkout"
  }
}

output "deployment_numbers" {
  value = module.appconfig.deployment_numbers
}
