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

module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "hub"
  tags        = { Team = "security" }

  plan             = "essentials"
  network_scanning = true
  aggregation      = { mode = "SPECIFIED_REGIONS", regions = ["eu-west-1"] }

  automation_rules = {
    guardduty-low = {
      description = "Hides low GuardDuty findings."
      order       = 1
      update      = { status_id = 3, comment = "Low findings are accepted." }
      criteria_json = jsonencode({
        CompositeOperator = "AND"
        CompositeFilters = [{
          Operator = "AND"
          StringFilters = [
            { FieldName = "metadata.product.name", Filter = { Comparison = "EQUALS", Value = "GuardDuty" } },
            { FieldName = "severity", Filter = { Comparison = "EQUALS", Value = "Low" } },
          ]
        }]
      })
    }
  }
}

resource "aws_cloudwatch_event_rule" "findings" {
  name = "security-hub-findings"

  event_pattern = jsonencode({
    source        = ["aws.securityhub"]
    "detail-type" = ["Findings Imported V2"]
  })
}
