terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# The aggregation Region. Connectors and the aggregator live here.
provider "aws" {
  region = "eu-west-1"
}

# security/kms declares an aws.replica alias for multi-Region keys; this key is single-Region.
provider "aws" {
  alias  = "replica"
  region = "eu-central-1"
}

# Customer managed key for the connectors. The caller owns the key and its policy.
module "connector_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = "payments"
  environment = "prod"
  name        = "shub-connector"
  description = "Security Hub V2 connector encryption"

  # The role that runs Terraform calls CreateConnectorV2 with this key.
  key_user_arns = {
    deployer = "arn:aws:iam::111122223333:role/terraform-deployer"
  }

  # Security Hub connector service principal, from the AWS page "KMS key policies for Security Hub
  # ticketing integrations". One entry per ticketing provider name.
  service_principals = {
    shub-connector-jira = {
      service            = "connector.securityhub.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      source_arns        = ["arn:aws:securityhub:eu-west-1:111122223333:connectorv2/*"]
      encryption_context = { "aws:securityhub:providerName" = "JIRA_CLOUD" }
    }
    shub-connector-servicenow = {
      service            = "connector.securityhub.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      source_arns        = ["arn:aws:securityhub:eu-west-1:111122223333:connectorv2/*"]
      encryption_context = { "aws:securityhub:providerName" = "SERVICENOW" }
    }
    shub-connector-describe = {
      service     = "connector.securityhub.amazonaws.com"
      actions     = ["kms:DescribeKey"]
      source_arns = ["arn:aws:securityhub:eu-west-1:111122223333:connectorv2/*"]
    }
  }
}

module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "shub"

  account = { create = true }

  aggregator = {
    create              = true
    region_linking_mode = "SPECIFIED_REGIONS"
    linked_regions      = ["eu-central-1", "us-east-1"]
  }

  features = {
    NETWORK_SCANNING = { feature_status = "ENABLED" }
  }

  automation_rules = {
    "suppress-informational" = {
      description = "Mark informational findings as suppressed"
      rule_order  = 1
      rule_status = "DISABLED"
      criteria = {
        ocsf_finding_criteria_json = jsonencode({
          CompositeFilters = [{
            StringFilters = [{ FieldName = "severity", Filter = { Value = "Informational", Comparison = "EQUALS" } }]
          }]
        })
      }
      action = {
        type                  = "FINDING_FIELDS_UPDATE"
        finding_fields_update = { comment = "Informational finding suppressed by rule", status_id = 3 }
      }
    }
  }

  kms_key_arn = module.connector_key.arn

  connectors = {
    jira-security = {
      description        = "Security findings to Jira project SEC"
      connector_provider = { jira_cloud = { project_key = "SEC" } }
    }
    servicenow-itsm = {
      description = "Security findings to ServiceNow ITSM"
      connector_provider = {
        service_now = {
          instance_name = "example-instance"
          secret_arn    = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:servicenow-credentials-AbCdEf"
        }
      }
    }
  }

  tags = {
    CostCentre = "security"
  }
}

output "connector_health" {
  value = module.security_hub.connector_health
}

output "connector_auth_urls" {
  value     = module.security_hub.connector_auth_urls
  sensitive = true
}
