terraform {
  required_version = ">= 1.10.0"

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

variable "db_password" {
  description = "Read from a secret source at apply time (for example TF_VAR_db_password from a CI secret). Ephemeral: not stored in state."
  type        = string
  ephemeral   = true
  sensitive   = true
}

module "ssm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/ssm?ref=<version>"

  application = "shop"
  environment = "prod"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  parameters = {
    "config/hosts"     = { type = "StringList", value = "10.0.1.10,10.0.2.10" }
    "config/log-level" = { type = "String", value = "warn", description = "Log level for the service" }
  }

  secure_parameters = {
    "db/password" = { description = "Database password", value_wo_version = 1 }
  }

  secure_values = {
    "db/password" = var.db_password
  }

  documents = {
    restart-service = {
      document_type   = "Command"
      document_format = "JSON"
      description     = "Restart the service unit on the instance"
      content = jsonencode({
        schemaVersion = "2.2"
        description   = "Restart the service unit"
        mainSteps = [{
          action = "aws:runShellScript"
          name   = "restart"
          inputs = { runCommand = ["systemctl restart shop"] }
        }]
      })
    }
  }
}

output "parameter_arns" {
  value = module.ssm.parameter_arns
}
