variable "sandbox_principal_arn" {
  type = string
}

provider "aws" {}

variables {
  application = "aoss-sbx"
  environment = "dev"
  name        = "test"
  type        = "search"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "collection" {
  variables {
    kms_key_arn = run.setup_kms.arn
    network     = { public = true, dashboards = true }
    writer_arns = { person = var.sandbox_principal_arn }
    alarms      = { create = true }
  }

  assert {
    condition     = startswith(output.endpoint, "https://") && length(output.alarm_arns) == 5
    error_message = "AWS must accept the group, the collection, both policies and the alarms."
  }
}

run "bedrock_only" {
  variables {
    kms_key_arn = run.setup_kms.arn
    network     = { bedrock = true }
    reader_arns = { person = var.sandbox_principal_arn }
    capacity    = { max_search = 4 }
  }

  assert {
    condition     = output.id == run.collection.id
    error_message = "New rights, networks and limits must keep the collection."
  }
}
