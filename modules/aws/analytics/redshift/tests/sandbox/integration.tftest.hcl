variable "sandbox_subnet_ids" {
  type = list(string)
}

variable "sandbox_security_group_id" {
  type = string
}

variable "sandbox_secret_arn" {
  type = string
}

variable "sandbox_table_arn" {
  type = string
}

variable "sandbox_topic_arn" {
  type = string
}

provider "aws" {}

variables {
  application        = "redshift-sbx"
  environment        = "dev"
  name               = "test"
  subnet_ids         = var.sandbox_subnet_ids
  security_group_ids = [var.sandbox_security_group_id]
  master_user        = { name = "sandbox_admin", secret_arn = var.sandbox_secret_arn }
  data_access        = { read_databases = ["default"] }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "serverless" {
  variables {
    kms_key_arn = run.setup_kms.arn
    alarms      = { create = true }
  }

  assert {
    condition     = strcontains(output.arn, ":workgroup/") && length(output.endpoint) > 0 && startswith(output.data_role_arn, "arn:")
    error_message = "AWS must accept the warehouse, its password, its role and its settings."
  }
}

run "sources_and_limits" {
  variables {
    kms_key_arn     = run.setup_kms.arn
    case_sensitive  = true
    allowed_sources = { arns = [var.sandbox_table_arn] }
    usage_limits    = { month = { type = "compute", amount = 10, action = "stop" } }
    logs            = { create = true }
  }

  assert {
    condition     = output.namespace_arn == run.serverless.namespace_arn
    error_message = "A change must keep the warehouse and its data."
  }
}

run "cluster" {
  state_key = "cluster"

  variables {
    name        = "nodes"
    type        = "cluster"
    kms_key_arn = run.setup_kms.arn
    alerts      = { team = { sns_topic_arn = var.sandbox_topic_arn } }

    cluster = {
      final_snapshot = false
      schedules      = { night = { action = "pause", schedule = "cron(0 20 ? * MON-FRI *)", enabled = false } }
    }
  }

  assert {
    condition     = strcontains(output.arn, ":cluster:") && length(output.endpoint) > 0
    error_message = "AWS must accept the cluster, its password, its role, an alert and a schedule."
  }
}
