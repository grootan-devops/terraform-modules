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

# Key and results bucket come from the caller's stack. The federated connector is deployed
# separately; the module receives only its function ARN. Placeholder ARNs are shown here.
module "analytics_workgroup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application                    = "shop"
  environment                    = "prod"
  name                           = "analysts"
  description                    = "Analyst queries over curated order data"
  kms_key_arn                    = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  output_location                = "s3://shop-prod-athena-results/analysts/"
  expected_bucket_owner          = "111122223333"
  bytes_scanned_cutoff_per_query = 53687091200
  tags = {
    Team = "data"
  }

  data_catalogs = {
    shop_glue = {
      type        = "GLUE"
      description = "Glue catalog of this account"
    }
    crm_connector = {
      type        = "LAMBDA"
      description = "Federated connector to the CRM replica"
      lambda_arn  = "arn:aws:lambda:us-east-1:111122223333:function:athena-crm-connector"
    }
  }
}

output "data_catalog_names" {
  value = module.analytics_workgroup.data_catalog_names
}
