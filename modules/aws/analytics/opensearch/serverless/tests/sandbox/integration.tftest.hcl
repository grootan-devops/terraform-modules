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

    terraform_role_arns = { person = var.sandbox_principal_arn }
    indexes             = { products = { fields = { title = "text", sku = "keyword" } } }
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

    terraform_role_arns = { person = var.sandbox_principal_arn }
    indexes             = { products = { fields = { title = "text", sku = "keyword", price = "float" } } }
  }

  assert {
    condition     = output.id == run.collection.id
    error_message = "New rights, networks and limits must keep the collection, and a private one must take a new field."
  }
}

run "vector_index" {
  state_key = "vector"

  variables {
    name                = "vector"
    type                = "vector"
    encryption          = "aws_key"
    network             = { bedrock = true }
    terraform_role_arns = { person = var.sandbox_principal_arn }

    indexes = {
      handbook = { vectors = { embedding = { dimensions = 1024 } }, fields = { team = "keyword" }, for_bedrock = true }
      photos   = { vectors = { photo = { dimensions = 512, distance = "cosinesimil", compression = "8x" }, bits = { dimensions = 1024, binary = true } } }
    }
  }

  assert {
    condition     = length([for index in values(aws_cloudcontrolapi_resource.index) : index if index.id != ""]) == 2
    error_message = "AWS must make both vector indexes in a private collection."
  }
}
