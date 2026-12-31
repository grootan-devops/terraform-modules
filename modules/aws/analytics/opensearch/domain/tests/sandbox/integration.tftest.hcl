variable "sandbox_region" {
  type = string
}

variable "sandbox_principal_arn" {
  type = string
}

variable "sandbox_zone" {
  type = string
}

variable "sandbox_subnet_id" {
  type = string
}

variable "sandbox_security_group_id" {
  type = string
}

provider "aws" {}

variables {
  application = "os-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.${var.sandbox_region}.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${var.sandbox_region}:*:log-group:/aws/opensearch/os-sbx-dev-test/*"] }]
      }
    }
  }
}

run "domain" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    admin_role_arn     = var.sandbox_principal_arn
    subnets            = { (var.sandbox_zone) = var.sandbox_subnet_id }
    security_group_ids = [var.sandbox_security_group_id]
    data_nodes         = { count = 1, disk_gib = 10 }
    logs               = { create = true, types = ["errors", "audit"] }
    alarms             = { create = true }
  }

  assert {
    condition     = endswith(output.arn, ":domain/os-sbx-dev-test") && length(output.log_group_arns) == 2 && length(output.endpoint) > 10
    error_message = "AWS must accept the domain, its policy, the logs with their policy, and the alarms."
  }
}

run "clients_and_settings" {
  variables {
    kms_key_arn           = run.setup_kms.arn
    admin_role_arn        = var.sandbox_principal_arn
    subnets               = { (var.sandbox_zone) = var.sandbox_subnet_id }
    security_group_ids    = [var.sandbox_security_group_id]
    data_nodes            = { count = 1, disk_gib = 20 }
    clients               = { app = { principal_arns = [var.sandbox_principal_arn] } }
    vpc_endpoint_accounts = [split(":", run.domain.arn)[4]]
  }

  assert {
    condition     = output.id == run.domain.id
    error_message = "A bigger disk, no logs and a new policy must keep the domain."
  }
}

run "coordinator_nodes_by_default" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    admin_role_arn     = var.sandbox_principal_arn
    subnets            = { (var.sandbox_zone) = var.sandbox_subnet_id }
    security_group_ids = [var.sandbox_security_group_id]
    data_nodes         = { disk_gib = 20 }
    master_nodes       = {}
    coordinator_nodes  = {}
  }

  assert {
    condition     = output.id == run.domain.id
    error_message = "AWS must accept coordinator nodes of the default type, and keep the domain."
  }
}
