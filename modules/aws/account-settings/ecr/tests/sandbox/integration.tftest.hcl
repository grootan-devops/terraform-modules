variable "sandbox_second_region" {
  type = string
}

variable "sandbox_principal_arn" {
  type = string
}

provider "aws" {}

variables {
  application = "ecr-settings-sbx"
  environment = "dev"
  name        = "test"
}

run "every_free_feature" {
  variables {
    scanning      = { scan_on_push = ["*"] }
    blob_mounting = true
    replication   = { spare = { regions = [var.sandbox_second_region], prefixes = ["ecr-settings-sbx/"] } }

    registry_statements = {
      Cache = { principal_arns = [var.sandbox_principal_arn], actions = ["ecr:BatchImportUpstreamImage"], prefixes = ["ecr-settings-sbx/"] }
    }
  }

  assert {
    condition     = can(regex("^[0-9]{12}$", output.id)) && length(aws_ecr_replication_configuration.this) == 1
    error_message = "AWS must accept scanning, replication and the registry policy."
  }
}
