variable "sandbox_database" {
  type = string
}

variable "sandbox_table" {
  type = string
}

variable "sandbox_column" {
  type = string
}

provider "aws" {}

variables {
  application = "lake-sbx"
  environment = "dev"
  name        = "test"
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

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
  }
}

run "setup_reader" {
  state_key = "reader"

  module {
    source = "../../security/iam/role"
  }

  variables {
    name             = "reader"
    trusted_services = ["glue.amazonaws.com"]
  }
}

run "location_and_grants" {
  variables {
    locations = { files = { bucket_arn = run.setup_bucket.arn, prefix = "lake/", kms_key_arns = [run.setup_kms.arn], creators = { reader = run.setup_reader.arn } } }
    data_tags = { lake-sbx-layer = ["bronze", "gold"] }
    tagged    = { gold = { database = var.sandbox_database, tags = { lake-sbx-layer = "gold" } } }

    database_creators = { reader = run.setup_reader.arn }

    grants = {
      database = { to = { reader = run.setup_reader.arn }, database = var.sandbox_database, access = "create_tables", opt_in = true }
      write    = { to = { reader = run.setup_reader.arn }, database = var.sandbox_database, tables = [var.sandbox_table], access = "write", opt_in = true }
      tag      = { to = { reader = run.setup_reader.arn }, data_tags = { lake-sbx-layer = ["gold"] } }
    }
  }

  assert {
    condition     = length(output.location_arns) == 1 && length(aws_lakeformation_opt_in.this) == 2 && length(aws_lakeformation_permissions.data_tags) == 2
    error_message = "AWS must accept the location, the tag, the grants and the opt-ins."
  }

  assert {
    condition     = aws_lakeformation_permissions.database_creators["reader"].permissions == toset(["CREATE_DATABASE"])
    error_message = "AWS must give the role only the right to make databases."
  }
}

run "location_and_grants_no_change" {
  command = plan

  variables {
    locations = { files = { bucket_arn = run.setup_bucket.arn, prefix = "lake/", kms_key_arns = [run.setup_kms.arn], creators = { reader = run.setup_reader.arn } } }
    data_tags = { lake-sbx-layer = ["bronze", "gold"] }
    tagged    = { gold = { database = var.sandbox_database, tags = { lake-sbx-layer = "gold" } } }

    database_creators = { reader = run.setup_reader.arn }

    grants = {
      database = { to = { reader = run.setup_reader.arn }, database = var.sandbox_database, access = "create_tables", opt_in = true }
      write    = { to = { reader = run.setup_reader.arn }, database = var.sandbox_database, tables = [var.sandbox_table], access = "write", opt_in = true }
      tag      = { to = { reader = run.setup_reader.arn }, data_tags = { lake-sbx-layer = ["gold"] } }
    }
  }

  assert {
    condition     = output.location_arns == run.location_and_grants.location_arns && length(aws_lakeformation_permissions.database_creators) == 1
    error_message = "A second plan must keep the location and every right."
  }
}

run "columns_and_rows" {
  variables {
    grants = {
      columns = { to = { reader = run.setup_reader.arn }, database = var.sandbox_database, tables = [var.sandbox_table], without_columns = [var.sandbox_column] }
    }
  }

  assert {
    condition     = length(aws_lakeformation_permissions.columns) == 1 && length(aws_lakeformation_permissions.tables) == 0 && length(aws_lakeformation_permissions.database_creators) == 0
    error_message = "AWS must take the write grant and the right to make databases back, and give only the other columns."
  }
}

run "row_filter" {
  variables {
    grants = {
      rows = { to = { reader = run.setup_reader.arn }, database = var.sandbox_database, tables = [var.sandbox_table], rows = "${var.sandbox_column} IS NOT NULL" }
    }
  }

  assert {
    condition     = length(aws_lakeformation_permissions.rows) == 1
    error_message = "AWS must accept the filter and its grant."
  }
}
