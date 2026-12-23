provider "aws" {}

variables {
  application = "s3tbl-sbx"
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
      s3tables-maintenance = {
        principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:*:s3tables:*:*:bucket/s3tbl-sbx-*/*"] }]
      }

      s3tables-putrows = {
        principals = { Service = ["putrows.s3tables.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:*:s3tables:*:*:bucket/s3tbl-sbx-*/table/*"] }]
      }

      topic = {
        principals = { Service = ["events.amazonaws.com", "sns.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:*:sns:*:*:s3tbl-sbx-*"] }]
      }
    }
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../../integration/sns"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
    publishers  = { alarms = "arn:aws:cloudwatch:${split(":", run.setup_kms.arn)[3]}:${split(":", run.setup_kms.arn)[4]}:alarm:*" }

    policy_statements = {
      EventBridge = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.setup_kms.arn)[4]] }]
      }
    }
  }
}

run "setup_target" {
  state_key = "target"

  variables {
    name          = "target"
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
  }

  assert {
    condition     = can(regex(":bucket/s3tbl-sbx-dev-target$", output.arn))
    error_message = "AWS creates the target table bucket."
  }
}

run "bucket_with_tables" {
  state_key = "main"

  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
    namespaces    = { sales = {} }

    tables = {
      orders = {
        namespace = "sales"
        schema    = [{ name = "order_id", type = "long", required = true }, { name = "total", type = "decimal(12,2)" }]
        putrows   = true
      }
      payments = {
        namespace   = "sales"
        encryption  = "customer_key"
        kms_key_arn = run.setup_kms.arn
        policy_statements = {
          Account = {
            principals = ["arn:aws:iam::${split(":", run.setup_kms.arn)[4]}:root"]
            actions    = ["s3tables:GetTable", "s3tables:GetTableData"]
          }
        }
        replicate_to = ["target"]
      }
    }

    policy_statements = {
      Account = {
        principals = ["arn:aws:iam::${split(":", run.setup_kms.arn)[4]}:root"]
        actions    = ["s3tables:GetTableBucket", "s3tables:ListTables"]
      }
    }

    replication = {
      destinations = { target = { table_bucket_arn = run.setup_target.arn, kms_key_arn = run.setup_kms.arn, all_tables = true } }
    }

    alarms = { create = true, sns_topic_arn = run.setup_topic.arn }
    alerts = { changes = { sns_topic_arn = run.setup_topic.arn } }
  }

  assert {
    condition     = length(output.table_arns) == 2 && length(output.alarm_arns) == 1 && length(output.alert_rule_arns) == 1 && output.replication_role_arn != null
    error_message = "AWS accepts the tables, the policies, the replication, the alarm and the alert."
  }
}

run "tables_of_another_stack" {
  state_key = "attach"

  variables {
    name                  = "attach"
    existing_table_bucket = { arn = run.bucket_with_tables.arn }
    kms_key_arn           = run.setup_kms.arn

    tables = {
      returns = { namespace = run.bucket_with_tables.namespaces["sales"], schema = [{ name = "return_id", type = "uuid", required = true }] }
    }
  }

  assert {
    condition     = startswith(output.table_arns["returns"], "${run.bucket_with_tables.arn}/table/")
    error_message = "Another call adds a table to the bucket."
  }
}

run "schema_change_keeps_the_table" {
  state_key = "main"

  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
    namespaces    = { sales = {} }

    tables = {
      orders = {
        namespace = "sales"
        schema    = [{ name = "order_id", type = "string" }]
      }
      payments = {
        namespace   = "sales"
        encryption  = "customer_key"
        kms_key_arn = run.setup_kms.arn
      }
    }
  }

  assert {
    condition     = output.table_arns == run.bucket_with_tables.table_arns
    error_message = "A new schema does not replace the table."
  }
}
