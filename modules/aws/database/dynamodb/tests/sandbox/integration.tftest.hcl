provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

variables {
  application         = "ddb-sbx"
  environment         = "dev"
  name                = "main"
  deletion_protection = false
  partition_key       = { name = "id" }
  sort_key            = { name = "at", type = "N" }
}

run "aws_key" {
  variables {
    encryption     = "aws_key"
    global_indexes = { by-state = { partition_keys = [{ name = "state" }, { name = "country" }], sort_keys = [{ name = "at", type = "N" }] } }
    ttl            = { attribute_name = "ends_at" }
    stream         = { view_type = "KEYS_ONLY" }
    capacity       = { max_read_units = 10, max_write_units = 10 }
  }

  assert {
    condition     = startswith(output.arn, "arn:") && startswith(output.stream_arn, output.arn)
    error_message = "AWS must create the table with an index of several keys, a stream and limits."
  }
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

run "setup_kms_replica" {
  state_key = "kms_replica"

  module {
    source = "../../security/kms"
  }

  providers = {
    aws = aws.replica
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "own_key" {
  variables {
    kms_key_arn    = run.setup_kms.arn
    global_indexes = { by-state = { partition_keys = [{ name = "state" }, { name = "country" }], sort_keys = [{ name = "at", type = "N" }] } }
    ttl            = { attribute_name = "ends_at" }
    stream         = { view_type = "KEYS_ONLY" }
    capacity       = { max_read_units = 10, max_write_units = 10 }
  }

  assert {
    condition     = output.arn == run.aws_key.arn && aws_dynamodb_table.this.server_side_encryption[0].kms_key_arn == run.setup_kms.arn
    error_message = "AWS must change the key of the same table, before the first copy comes."
  }
}

run "everything" {
  variables {
    kms_key_arn          = run.setup_kms.arn
    global_indexes       = { by-state = { partition_keys = [{ name = "state" }], attributes = ["email"] } }
    capacity             = { max_read_units = 20, max_write_units = 20 }
    ttl                  = { attribute_name = "ends_at" }
    stream               = { reader_arns = { own = "arn:aws:iam::${split(":", run.aws_key.arn)[4]}:root" } }
    replicas             = { us-west-2 = { kms_key_arn = run.setup_kms_replica.arn, deletion_protection = false } }
    reader_arns          = { own = "arn:aws:iam::${split(":", run.aws_key.arn)[4]}:root" }
    contributor_insights = { enabled = true, indexes = ["by-state"] }
    alarms               = { create = true }
  }

  assert {
    condition     = output.arn == run.aws_key.arn && length(output.replica_stream_arns) == 1 && length(output.alarm_arns) == 6
    error_message = "AWS must change the same table, and take the policy and the copy with its own key."
  }
}

run "copy_removed" {
  variables {
    kms_key_arn    = run.setup_kms.arn
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], attributes = ["email"] } }
    capacity       = { max_read_units = 20, max_write_units = 20 }
    ttl            = { attribute_name = "ends_at" }
    stream         = {}
  }

  assert {
    condition     = output.arn == run.aws_key.arn && length(output.replica_arns) == 0
    error_message = "AWS must take the copy away while the stream stays on."
  }
}

run "provisioned" {
  variables {
    kms_key_arn    = run.setup_kms.arn
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], attributes = ["email"], read_units = 1, write_units = 1 } }
    capacity       = { mode = "provisioned", read = { min = 2, max = 4 }, write = { min = 2, max = 4 } }
    ttl            = { attribute_name = "ends_at" }
  }

  assert {
    condition     = output.arn == run.aws_key.arn && length(aws_appautoscaling_policy.this) == 2
    error_message = "AWS must change the same table to provisioned capacity with auto scaling."
  }
}

run "restored" {
  state_key = "restored"

  variables {
    name           = "restored"
    kms_key_arn    = run.setup_kms.arn
    restore        = { table_arn = run.provisioned.arn }
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], attributes = ["email"], read_units = 1, write_units = 1 } }
    capacity       = { mode = "provisioned", read = { min = 2, max = 4 }, write = { min = 2, max = 4 } }
  }

  assert {
    condition     = output.name == "ddb-sbx-dev-restored"
    error_message = "AWS must restore the newest state into a new table."
  }
}

run "restored_second_apply" {
  state_key = "restored"

  variables {
    name           = "restored"
    kms_key_arn    = run.setup_kms.arn
    table_class    = "STANDARD_INFREQUENT_ACCESS"
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], attributes = ["email"], read_units = 1, write_units = 1 } }
    capacity       = { mode = "provisioned", read = { min = 2, max = 4 }, write = { min = 2, max = 4 } }
  }

  assert {
    condition     = output.arn == run.restored.arn && aws_dynamodb_table.this.tags_all["ManagedBy"] == "Terraform" && aws_dynamodb_table.this.table_class == "STANDARD_INFREQUENT_ACCESS"
    error_message = "The second apply must keep the table and set what the restore left out."
  }
}
