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

    items = {
      types = jsonencode({
        id       = "a"
        at       = 1
        text     = "A \"quote\", a <tag> and ü"
        empty    = ""
        whole    = 12345678901234567890
        part     = -1.5
        on       = true
        off      = false
        none     = null
        tags     = ["x", 2, true, null]
        no_tags  = []
        owner    = { team = "shop", size = 3, main = true, left = null }
        no_owner = {}
      })

      small = jsonencode({ id = "b", at = 0, share = 0.0000001 })
    }
  }

  assert {
    condition     = output.arn == run.aws_key.arn && aws_dynamodb_table.this.server_side_encryption[0].kms_key_arn == run.setup_kms.arn
    error_message = "AWS must change the key of the same table, before the first copy comes."
  }

  assert {
    condition = jsonencode(jsondecode(aws_dynamodb_table_item.this["types"].item)) == jsonencode({
      id       = { S = "a" }
      at       = { N = "1" }
      text     = { S = "A \"quote\", a <tag> and ü" }
      empty    = { S = "" }
      whole    = { N = "12345678901234567890" }
      part     = { N = "-1.5" }
      on       = { BOOL = true }
      off      = { BOOL = false }
      none     = { NULL = true }
      tags     = { L = [{ S = "x" }, { N = "2" }, { BOOL = true }, { NULL = true }] }
      no_tags  = { L = [] }
      owner    = { M = { team = { S = "shop" }, size = { N = "3" }, main = { BOOL = true }, left = { NULL = true } } }
      no_owner = { M = {} }
    })
    error_message = "AWS must keep each value with its type. Got ${aws_dynamodb_table_item.this["types"].item}."
  }
}

run "own_key_no_change" {
  command = plan

  variables {
    kms_key_arn    = run.setup_kms.arn
    global_indexes = { by-state = { partition_keys = [{ name = "state" }, { name = "country" }], sort_keys = [{ name = "at", type = "N" }] } }
    ttl            = { attribute_name = "ends_at" }
    stream         = { view_type = "KEYS_ONLY" }
    capacity       = { max_read_units = 10, max_write_units = 10 }

    items = {
      types = jsonencode({
        id       = "a"
        at       = 1
        text     = "A \"quote\", a <tag> and ü"
        empty    = ""
        whole    = 12345678901234567890
        part     = -1.5
        on       = true
        off      = false
        none     = null
        tags     = ["x", 2, true, null]
        no_tags  = []
        owner    = { team = "shop", size = 3, main = true, left = null }
        no_owner = {}
      })

      small = jsonencode({ id = "b", at = 0, share = 0.0000001 })
    }
  }

  assert {
    condition     = output.arn == run.own_key.arn && length(aws_dynamodb_table_item.this) == 2
    error_message = "A second plan must keep the table and its items."
  }
}

run "items_changed" {
  variables {
    kms_key_arn    = run.setup_kms.arn
    global_indexes = { by-state = { partition_keys = [{ name = "state" }, { name = "country" }], sort_keys = [{ name = "at", type = "N" }] } }
    ttl            = { attribute_name = "ends_at" }
    stream         = { view_type = "KEYS_ONLY" }
    capacity       = { max_read_units = 10, max_write_units = 10 }

    items = {
      types = jsonencode({ id = "a", at = 1, on = "yes", tags = ["y"], added = 5 })
      small = jsonencode({ id = "c", at = 2, share = 0.5 })
    }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_dynamodb_table_item.this["types"].item)) == jsonencode({ id = { S = "a" }, at = { N = "1" }, on = { S = "yes" }, tags = { L = [{ S = "y" }] }, added = { N = "5" } })
    error_message = "AWS must change the type of a value, add one and take the others away. Got ${aws_dynamodb_table_item.this["types"].item}."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_dynamodb_table_item.this["small"].item)) == jsonencode({ id = { S = "c" }, at = { N = "2" }, share = { N = "0.5" } })
    error_message = "Another key must give a new item. Got ${aws_dynamodb_table_item.this["small"].item}."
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
    ttl            = { attribute_name = "ends_at" }

    capacity = {
      mode = "provisioned"

      read = {
        min                         = 2
        max                         = 4
        wait_after_adding_seconds   = 0
        wait_after_removing_seconds = 300
        schedules                   = { sale = { expression = "cron(0 6 * * ? *)", timezone = "Europe/Berlin", min = 3, max = 4, start_time = "2035-01-01T00:00:00Z", end_time = "2035-02-01T00:00:00Z" } }
      }

      write = {
        min                         = 2
        max                         = 4
        wait_after_adding_seconds   = 60
        wait_after_removing_seconds = 3600
        schedules                   = { later = { expression = "rate(1 day)", min = 2, max = 3, start_time = "2035-01-01T00:00:00Z" } }
      }
    }
  }

  assert {
    condition     = output.arn == run.aws_key.arn && length(aws_appautoscaling_policy.this) == 2
    error_message = "AWS must change the same table to provisioned capacity with auto scaling."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["read"].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 0 && aws_appautoscaling_policy.this["read"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 300 && aws_appautoscaling_policy.this["write"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 3600
    error_message = "AWS must keep the pauses."
  }

  assert {
    condition     = startswith(aws_appautoscaling_scheduled_action.this["write/later"].arn, "arn:") && aws_appautoscaling_scheduled_action.this["read/sale"].start_time == "2035-01-01T00:00:00Z" && aws_appautoscaling_scheduled_action.this["read/sale"].end_time == "2035-02-01T00:00:00Z"
    error_message = "AWS must accept the schedules and return their dates in UTC."
  }
}

run "provisioned_no_change" {
  command = plan

  variables {
    kms_key_arn    = run.setup_kms.arn
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], attributes = ["email"], read_units = 1, write_units = 1 } }
    ttl            = { attribute_name = "ends_at" }

    capacity = {
      mode = "provisioned"

      read = {
        min                         = 2
        max                         = 4
        wait_after_adding_seconds   = 0
        wait_after_removing_seconds = 300
        schedules                   = { sale = { expression = "cron(0 6 * * ? *)", timezone = "Europe/Berlin", min = 3, max = 4, start_time = "2035-01-01T00:00:00Z", end_time = "2035-02-01T00:00:00Z" } }
      }

      write = {
        min                         = 2
        max                         = 4
        wait_after_adding_seconds   = 60
        wait_after_removing_seconds = 3600
        schedules                   = { later = { expression = "rate(1 day)", min = 2, max = 3, start_time = "2035-01-01T00:00:00Z" } }
      }
    }
  }

  assert {
    condition     = output.arn == run.provisioned.arn && length(aws_appautoscaling_scheduled_action.this) == 2
    error_message = "A second plan must keep the table, its scaling and its schedules."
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
