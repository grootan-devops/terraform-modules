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
    signing       = { test = { repositories = ["ecr-settings-sbx/*"], valid_months = 1 }, all = {} }
    replication   = { spare = { regions = [var.sandbox_second_region], prefixes = ["ecr-settings-sbx/"] } }

    registry_statements = {
      Cache = { principal_arns = [var.sandbox_principal_arn], actions = ["ecr:BatchImportUpstreamImage"], prefixes = ["ecr-settings-sbx/"] }
    }
  }

  assert {
    condition     = can(regex("^[0-9]{12}$", output.id)) && length(aws_ecr_replication_configuration.this) == 1
    error_message = "AWS must accept scanning, replication and the registry policy."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.signing[0].properties).RegistryId == output.id && length(output.signing_policy_json) == 2
    error_message = "AWS must accept the signing rules and both profiles."
  }
}
