# Sandbox account only; never run against a shared account. Creates and destroys real log groups.
# terraform test -test-directory=tests/sandbox -var kms_key_arn=<arn>
# Targets the latest Terraform release (run-block state_key).
# The key must be a customer managed symmetric key in the provider's Region whose policy holds the
# README statements K1 (one entry per log group below), K2 and K4.
#
# Checks that need a manual step in the same sandbox, recorded in the README "Known caveats":
# OQ4  aws logs put-metric-filter / put-subscription-filter / put-index-policy on the
#      infrequent_access group below: record whether the API rejects them.
# OQ10 subscription filter to a Firehose stream with and without role_arn.
# OQ18 DeliveryErrors DestinationType dimension values after a failing delivery.
# OQ22 tag-only update and provider default_tags merge on the standard group.
# OQ13 terraform plan -detailed-exitcode on the delivery group after apply.
# OQ13 if delivery_children fails, record which child AWS rejects on DELIVERY and add a plan-time
#      class check for it.

variables {
  application = "itest"
  environment = "dev"
  name        = "loggroup"
}

run "standard" {
  variables {
    log_group_name = "/itest/log-group/standard"
    log_streams    = ["probe"]

    producers = {
      delivery = {
        service         = "delivery.logs.amazonaws.com"
        source_accounts = [split(":", var.kms_key_arn)[4]]
      }
    }

    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "ITestErrorCount"
        metric_namespace = "ITest/LogGroup"
        metric_value     = "1"
      }
    }

    index_policy = {
      create = true
      fields = {
        RequestId = {}
      }
    }

    anomaly_detector = {
      create = true
    }
  }

  # OQ17: the apply succeeding with the key shows the K1 grant is accepted.
  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "The log group must be associated with kms_key_arn."
  }

  assert {
    condition     = output.arn == "arn:aws:logs:${split(":", var.kms_key_arn)[3]}:${split(":", var.kms_key_arn)[4]}:log-group:/itest/log-group/standard"
    error_message = "The log group ARN must have no :* suffix."
  }

  # OQ14: AWS accepted the <arn>:log-stream:* resource form.
  assert {
    condition     = length(aws_cloudwatch_log_resource_policy.this) == 1 && aws_cloudwatch_log_resource_policy.this[0].revision_id != null
    error_message = "The producers resource policy must be created."
  }

  # OQ12: enabled and tags are accepted on the anomaly detector.
  assert {
    condition     = output.anomaly_detector_arn != null && aws_cloudwatch_log_anomaly_detector.this[0].tags_all["ManagedBy"] == "Terraform"
    error_message = "The anomaly detector must be created with tags."
  }
}

run "standard_refresh" {
  command = plan

  variables {
    log_group_name = "/itest/log-group/standard"
    log_streams    = ["probe"]

    producers = {
      delivery = {
        service         = "delivery.logs.amazonaws.com"
        source_accounts = [split(":", var.kms_key_arn)[4]]
      }
    }

    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "ITestErrorCount"
        metric_namespace = "ITest/LogGroup"
        metric_value     = "1"
      }
    }

    index_policy = {
      create = true
      fields = {
        RequestId = {}
      }
    }

    anomaly_detector = {
      create = true
    }
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 7 && aws_cloudwatch_log_group.this.log_group_class == "STANDARD"
    error_message = "A refresh must read back the applied retention and class."
  }
}

# OQ2: create INFREQUENT_ACCESS and read it back. The class may read back as ESSENTIALS; with
# ignore_changes the plan must still be empty (confirm with terraform plan -detailed-exitcode).
run "infrequent_access" {
  state_key = "infrequent_access"

  variables {
    log_group_name  = "/itest/log-group/infrequent-access"
    log_group_class = "INFREQUENT_ACCESS"
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "INFREQUENT_ACCESS must accept the key."
  }
}

run "infrequent_access_read_back" {
  command   = plan
  state_key = "infrequent_access"

  variables {
    log_group_name  = "/itest/log-group/infrequent-access"
    log_group_class = "INFREQUENT_ACCESS"
  }

  assert {
    condition     = contains(["INFREQUENT_ACCESS", "ESSENTIALS"], aws_cloudwatch_log_group.this.log_group_class)
    error_message = "The class must read back as INFREQUENT_ACCESS or ESSENTIALS."
  }
}

# OQ13: DELIVERY with a customer managed key and no retention.
run "delivery" {
  state_key = "delivery"

  variables {
    log_group_name  = "/itest/log-group/delivery"
    log_group_class = "DELIVERY"
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "DELIVERY must accept the key."
  }

  # State after create holds the value AWS reads back. A non-null value means DELIVERY drifts
  # against the module's null retention on every plan.
  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == null
    error_message = "AWS read back retention_in_days for DELIVERY; the module would show perpetual drift. Record the value (OQ13)."
  }
}

# Refreshes the DELIVERY group after apply. Planned retention is the config value (null), so drift
# shows as a non-empty plan: confirm with terraform plan -detailed-exitcode (exit 0 expected).
run "delivery_read_back" {
  command   = plan
  state_key = "delivery"

  variables {
    log_group_name  = "/itest/log-group/delivery"
    log_group_class = "DELIVERY"
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.log_group_class == "DELIVERY" && aws_cloudwatch_log_group.this.retention_in_days == null
    error_message = "After refresh, the planned DELIVERY group must still send no retention; record the read-back retention if this fails."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "DELIVERY must keep the key after refresh."
  }
}

# OQ13: AWS does not state whether a DELIVERY group accepts a data protection policy, pre-created
# log streams or a resource policy. The module allows them at plan; this run confirms or refutes it.
run "delivery_children" {
  state_key = "delivery_children"

  variables {
    log_group_name  = "/itest/log-group/delivery-children"
    log_group_class = "DELIVERY"
    log_streams     = ["probe"]

    producers = {
      delivery = {
        service         = "delivery.logs.amazonaws.com"
        source_accounts = [split(":", var.kms_key_arn)[4]]
      }
    }

    data_protection = {
      create           = true
      data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_stream.this) == 1
    error_message = "DELIVERY must accept a pre-created log stream."
  }

  assert {
    condition     = length(aws_cloudwatch_log_resource_policy.this) == 1 && aws_cloudwatch_log_resource_policy.this[0].revision_id != null
    error_message = "DELIVERY must accept the producers resource policy."
  }

  assert {
    condition     = length(aws_cloudwatch_log_data_protection_policy.this) == 1
    error_message = "DELIVERY must accept a data protection policy."
  }
}
