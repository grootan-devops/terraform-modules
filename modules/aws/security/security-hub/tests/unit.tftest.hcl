mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

variables {
  application = "payments"
  environment = "dev"
  name        = "shub"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
}

# B1: defaults plan nothing. kms_key_arn is required, so the key check always runs and the
# kms_key_arn output is never null.
run "defaults" {
  command = plan

  assert {
    condition     = length(aws_securityhub_account_v2.this) == 0 && length(aws_securityhub_aggregator_v2.this) == 0
    error_message = "Defaults must not enable Security Hub V2 or create an aggregator."
  }

  assert {
    condition     = length(aws_securityhub_feature_v2.this) == 0 && length(aws_securityhub_automation_rule_v2.this) == 0 && length(aws_securityhub_connector_v2.this) == 0
    error_message = "Defaults must not create features, automation rules or connectors."
  }

  assert {
    condition     = data.aws_kms_key.this.key_id == "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    error_message = "The inline key check reads kms_key_arn even when no connector is set."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    error_message = "The kms_key_arn output is the key ARN read back from KMS, never null, even without connectors."
  }

  assert {
    condition     = output.name == "payments-dev-shub" && output.arn == null && output.id == null
    error_message = "name renders application-environment-name; arn and id are null without the account."
  }
}

run "account_and_aggregator" {
  command = plan

  variables {
    account    = { create = true }
    aggregator = { create = true }
  }

  assert {
    condition     = length(aws_securityhub_account_v2.this) == 1 && length(aws_securityhub_aggregator_v2.this) == 1
    error_message = "account.create and aggregator.create must each create one resource."
  }

  assert {
    condition     = aws_securityhub_aggregator_v2.this[0].region_linking_mode == "ALL_REGIONS" && aws_securityhub_aggregator_v2.this[0].linked_regions == null
    error_message = "The aggregator defaults to ALL_REGIONS with no linked_regions."
  }

  assert {
    condition = aws_securityhub_account_v2.this[0].tags == tomap({
      Application = "payments"
      Environment = "dev"
      Name        = "payments-dev-shub"
      ManagedBy   = "Terraform"
    })
    error_message = "The account carries the four mandatory tags."
  }

  assert {
    condition     = aws_securityhub_aggregator_v2.this[0].tags["Name"] == "payments-dev-shub-aggregator"
    error_message = "The aggregator Name tag is the rendered name with the -aggregator suffix."
  }
}

run "aggregator_specified_regions" {
  command = plan

  variables {
    aggregator = {
      create              = true
      region_linking_mode = "SPECIFIED_REGIONS"
      linked_regions      = ["eu-central-1", "us-east-1"]
    }
  }

  assert {
    condition     = aws_securityhub_aggregator_v2.this[0].linked_regions == toset(["eu-central-1", "us-east-1"])
    error_message = "linked_regions are passed through for SPECIFIED_REGIONS."
  }
}

run "features_and_rules" {
  command = plan

  variables {
    account  = { create = true }
    features = { NETWORK_SCANNING = { feature_status = "ENABLED" } }
    automation_rules = {
      "suppress-low" = {
        rule_order = 1
        criteria = {
          ocsf_finding_criteria_json = jsonencode({
            CompositeFilters = [{
              StringFilters = [{ FieldName = "severity", Filter = { Value = "Low", Comparison = "EQUALS" } }]
            }]
          })
        }
        action = {
          type                  = "FINDING_FIELDS_UPDATE"
          finding_fields_update = { comment = "Low severity accepted", status_id = 3 }
        }
      }
    }
  }

  assert {
    condition     = aws_securityhub_feature_v2.this["NETWORK_SCANNING"].feature_status == "ENABLED"
    error_message = "NETWORK_SCANNING must be planned as ENABLED."
  }

  assert {
    condition     = output.feature_statuses == { NETWORK_SCANNING = "ENABLED" }
    error_message = "feature_statuses maps the feature name to its status."
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["suppress-low"].rule_status == "ENABLED" && aws_securityhub_automation_rule_v2.this["suppress-low"].rule_order == 1
    error_message = "The rule defaults to ENABLED and keeps its rule_order."
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["suppress-low"].description == "Security Hub automation rule suppress-low managed by payments-dev-shub"
    error_message = "A rule without a description gets the rendered description."
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["suppress-low"].action[0].type == "FINDING_FIELDS_UPDATE" && aws_securityhub_automation_rule_v2.this["suppress-low"].action[0].finding_fields_update[0].status_id == 3 && length(aws_securityhub_automation_rule_v2.this["suppress-low"].action[0].external_integration_configuration) == 0
    error_message = "The action renders only the finding_fields_update block."
  }
}

run "rule_external_integration" {
  command = plan

  variables {
    automation_rules = {
      "ticket-critical" = {
        description = "Open a ticket for critical findings"
        rule_order  = 2
        rule_status = "DISABLED"
        criteria    = { ocsf_finding_criteria_json = jsonencode({ CompositeFilters = [] }) }
        action = {
          type                               = "EXTERNAL_INTEGRATION"
          external_integration_configuration = { connector_arn = "arn:aws:securityhub:eu-west-1:111122223333:connectorv2/abc123" }
        }
      }
    }
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["ticket-critical"].action[0].external_integration_configuration[0].connector_arn == "arn:aws:securityhub:eu-west-1:111122223333:connectorv2/abc123"
    error_message = "The external integration connector ARN is passed through."
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["ticket-critical"].rule_status == "DISABLED" && aws_securityhub_automation_rule_v2.this["ticket-critical"].description == "Open a ticket for critical findings"
    error_message = "rule_status and description are passed through."
  }
}

run "connector_jira" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jira-main = {
        description        = "Jira project SEC"
        connector_provider = { jira_cloud = { project_key = "SEC" } }
      }
    }
  }

  assert {
    condition     = aws_securityhub_connector_v2.this["jira-main"].connector_provider[0].jira_cloud[0].project_key == "SEC" && length(aws_securityhub_connector_v2.this["jira-main"].connector_provider[0].service_now) == 0 && length(aws_securityhub_connector_v2.this["jira-main"].connector_provider[0].azure) == 0
    error_message = "A Jira connector renders only the jira_cloud block."
  }

  assert {
    condition     = aws_securityhub_connector_v2.this["jira-main"].kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    error_message = "The connector is encrypted with the caller's key."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    error_message = "The kms_key_arn output is the key ARN read back from KMS."
  }
}

run "connector_service_now" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      snow-itsm = {
        connector_provider = {
          service_now = {
            instance_name = "example-instance"
            secret_arn    = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:snow-AbCdEf"
          }
        }
      }
    }
  }

  assert {
    condition     = aws_securityhub_connector_v2.this["snow-itsm"].connector_provider[0].service_now[0].secret_arn == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:snow-AbCdEf"
    error_message = "The ServiceNow connector receives the secret ARN only."
  }

  assert {
    condition     = aws_securityhub_connector_v2.this["snow-itsm"].kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    error_message = "A key ID input reaches the connector as the key ARN read back from KMS."
  }
}

run "connector_azure" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      azure-sub = {
        connector_provider = {
          azure = {
            aws_config_connector_arn = "arn:aws:config:eu-west-1:111122223333:connector/abc"
            azure_regions            = ["westeurope"]
            scope_configuration      = { scope_type = "SUBSCRIPTION", scope_values = ["00000000-0000-0000-0000-000000000000"] }
          }
        }
      }
      azure-tenant = {
        connector_provider = {
          azure = {
            aws_config_connector_arn = "arn:aws:config:eu-west-1:111122223333:connector/def"
            azure_regions            = ["northeurope"]
            scope_configuration      = { scope_type = "TENANT" }
          }
        }
      }
    }
  }

  assert {
    condition     = aws_securityhub_connector_v2.this["azure-sub"].connector_provider[0].azure[0].scope_configuration[0].scope_values == toset(["00000000-0000-0000-0000-000000000000"])
    error_message = "SUBSCRIPTION scope passes its scope_values."
  }

  assert {
    condition     = aws_securityhub_connector_v2.this["azure-tenant"].connector_provider[0].azure[0].scope_configuration[0].scope_values == null
    error_message = "TENANT scope sends no scope_values."
  }
}

run "sensitive_auth_url" {
  command = apply

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jira-main = { connector_provider = { jira_cloud = { project_key = "SEC" } } }
      snow-itsm = {
        connector_provider = {
          service_now = {
            instance_name = "example-instance"
            secret_arn    = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:snow-AbCdEf"
          }
        }
      }
    }
  }

  assert {
    condition     = issensitive(output.connector_auth_urls)
    error_message = "connector_auth_urls must be sensitive."
  }

  assert {
    condition     = keys(nonsensitive(output.connector_auth_urls)) == ["jira-main"]
    error_message = "connector_auth_urls holds Jira Cloud connectors only."
  }

  assert {
    condition     = keys(output.connector_arns) == ["jira-main", "snow-itsm"] && keys(output.connector_ids) == ["jira-main", "snow-itsm"] && keys(output.connector_health) == ["jira-main", "snow-itsm"]
    error_message = "connector maps are keyed by connector name."
  }
}

# B2: caller tags are kept.
run "caller_tags" {
  command = plan

  variables {
    tags        = { CostCentre = "cc-42" }
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jira-main = {
        connector_provider = { jira_cloud = { project_key = "SEC" } }
        tags               = { Team = "secops" }
      }
    }
    automation_rules = {
      "suppress-low" = {
        rule_order = 1
        criteria   = { ocsf_finding_criteria_json = "{}" }
        action     = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  assert {
    condition     = aws_securityhub_connector_v2.this["jira-main"].tags["CostCentre"] == "cc-42" && aws_securityhub_connector_v2.this["jira-main"].tags["Team"] == "secops"
    error_message = "Connector tags keep the caller tags and the connector tags."
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["suppress-low"].tags["CostCentre"] == "cc-42" && aws_securityhub_aggregator_v2.this[0].tags["CostCentre"] == "cc-42"
    error_message = "Rule and aggregator tags keep the caller tags."
  }
}

# B3: caller Name and ManagedBy lose.
run "tag_precedence" {
  command = plan

  variables {
    tags        = { Name = "caller", ManagedBy = "caller" }
    account     = { create = true }
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jira-main = {
        connector_provider = { jira_cloud = { project_key = "SEC" } }
        tags               = { Name = "connector", ManagedBy = "connector", Application = "other" }
      }
    }
  }

  assert {
    condition     = aws_securityhub_connector_v2.this["jira-main"].tags["Name"] == "payments-dev-shub-jira-main" && aws_securityhub_connector_v2.this["jira-main"].tags["ManagedBy"] == "Terraform" && aws_securityhub_connector_v2.this["jira-main"].tags["Application"] == "payments"
    error_message = "Mandatory tags win over caller and connector tags."
  }

  assert {
    condition     = aws_securityhub_account_v2.this[0].tags["Name"] == "payments-dev-shub" && aws_securityhub_account_v2.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "Mandatory tags win on the account."
  }
}

# B4: environment is a label.
run "environment_label_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_label_dev" {
  command = plan

  variables {
    environment = "dev"
    account     = { create = true }
    aggregator  = { create = true }
  }

  assert {
    condition     = aws_securityhub_aggregator_v2.this[0].region_linking_mode == "ALL_REGIONS" && length(aws_securityhub_account_v2.this) == 1 && aws_securityhub_account_v2.this[0].tags["Environment"] == "dev"
    error_message = "dev plans the same resources as prod apart from labels."
  }
}

run "environment_label_prod" {
  command = plan

  variables {
    environment = "prod"
    account     = { create = true }
    aggregator  = { create = true }
  }

  assert {
    condition     = aws_securityhub_aggregator_v2.this[0].region_linking_mode == "ALL_REGIONS" && length(aws_securityhub_account_v2.this) == 1 && aws_securityhub_account_v2.this[0].tags["Environment"] == "prod"
    error_message = "prod plans the same resources as dev apart from labels."
  }

  assert {
    condition     = output.name == "payments-prod-shub" && run.environment_label_dev.name == "payments-dev-shub"
    error_message = "Only the labels differ between dev and prod."
  }
}

# B5: a connector name over 128 characters fails V11, it is not truncated.
run "long_name" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      (join("", [for i in range(129) : "a"])) = { connector_provider = { jira_cloud = { project_key = "SEC" } } }
    }
  }

  expect_failures = [var.connectors]
}

# B6: the inline key check.
run "kms_key_disabled" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_aws_managed" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_wrong_spec" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_wrong_usage" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_other_account" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:444455556666:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:444455556666:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# Governance inputs.
run "application_invalid" {
  command = plan

  variables {
    application = "Payments_App"
  }

  expect_failures = [var.application]
}

run "name_invalid" {
  command = plan

  variables {
    name = "-shub"
  }

  expect_failures = [var.name]
}

run "rendered_name_too_long" {
  command = plan

  variables {
    name = join("", [for i in range(60) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(43) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

# V1. linked_regions is set so only the linking-mode rule trips, not the linked_regions rule.
run "aggregator_bad_linking_mode" {
  command = plan

  variables {
    aggregator = { create = true, region_linking_mode = "SOME_REGIONS", linked_regions = ["eu-west-1"] }
  }

  expect_failures = [var.aggregator]
}

# V2
run "aggregator_specified_without_regions" {
  command = plan

  variables {
    aggregator = { create = true, region_linking_mode = "SPECIFIED_REGIONS" }
  }

  expect_failures = [var.aggregator]
}

run "aggregator_all_regions_with_regions" {
  command = plan

  variables {
    aggregator = { create = true, region_linking_mode = "ALL_REGIONS", linked_regions = ["eu-west-1"] }
  }

  expect_failures = [var.aggregator]
}

run "aggregator_bad_region_code" {
  command = plan

  variables {
    aggregator = { create = true, region_linking_mode = "ALL_REGIONS_EXCEPT_SPECIFIED", linked_regions = ["Europe-West"] }
  }

  expect_failures = [var.aggregator]
}

# V3
run "connectors_without_aggregator" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jira-main = { connector_provider = { jira_cloud = { project_key = "SEC" } } }
    }
  }

  expect_failures = [var.connectors]
}

# V4
run "feature_unknown" {
  command = plan

  variables {
    features = { MALWARE_SCANNING = { feature_status = "ENABLED" } }
  }

  expect_failures = [var.features]
}

# V5
run "feature_bad_status" {
  command = plan

  variables {
    features = { NETWORK_SCANNING = { feature_status = "ON" } }
  }

  expect_failures = [var.features]
}

# V7
run "rule_bad_name" {
  command = plan

  variables {
    automation_rules = {
      "bad/name" = {
        rule_order = 1
        criteria   = { ocsf_finding_criteria_json = "{}" }
        action     = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  expect_failures = [var.automation_rules]
}

run "rule_empty_description" {
  command = plan

  variables {
    automation_rules = {
      "suppress-low" = {
        description = " "
        rule_order  = 1
        criteria    = { ocsf_finding_criteria_json = "{}" }
        action      = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  expect_failures = [var.automation_rules]
}

# V8
run "rule_zero_order" {
  command = plan

  variables {
    automation_rules = {
      "suppress-low" = {
        rule_order = 0
        criteria   = { ocsf_finding_criteria_json = "{}" }
        action     = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  expect_failures = [var.automation_rules]
}

run "rule_order_over_1000" {
  command = plan

  variables {
    automation_rules = {
      "suppress-low" = {
        rule_order = 1001
        criteria   = { ocsf_finding_criteria_json = "{}" }
        action     = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  expect_failures = [var.automation_rules]
}

run "rule_order_1000" {
  command = plan

  variables {
    automation_rules = {
      "suppress-low" = {
        rule_order = 1000
        criteria   = { ocsf_finding_criteria_json = "{}" }
        action     = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["suppress-low"].rule_order == 1000
    error_message = "rule_order 1000 is the upper bound and is accepted."
  }
}

# AWS RuleOrder is a float from 1.0 to 1000.0, so a fractional order is accepted.
run "rule_fractional_order" {
  command = plan

  variables {
    automation_rules = {
      "suppress-low" = {
        rule_order = 1.5
        criteria   = { ocsf_finding_criteria_json = "{}" }
        action     = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["suppress-low"].rule_order == 1.5
    error_message = "A fractional rule_order inside 1.0 to 1000.0 is accepted and kept."
  }
}

# V9
run "rule_bad_status" {
  command = plan

  variables {
    automation_rules = {
      "suppress-low" = {
        rule_order  = 1
        rule_status = "PAUSED"
        criteria    = { ocsf_finding_criteria_json = "{}" }
        action      = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  expect_failures = [var.automation_rules]
}

# V10
run "rule_null_criteria" {
  command = plan

  variables {
    automation_rules = {
      "suppress-low" = {
        rule_order = 1
        criteria   = null
        action     = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  expect_failures = [var.automation_rules]
}

run "rule_criteria_not_json" {
  command = plan

  variables {
    automation_rules = {
      "suppress-low" = {
        rule_order = 1
        criteria   = { ocsf_finding_criteria_json = "severity = Low" }
        action     = { type = "FINDING_FIELDS_UPDATE", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  expect_failures = [var.automation_rules]
}

run "rule_action_type_mismatch" {
  command = plan

  variables {
    automation_rules = {
      "suppress-low" = {
        rule_order = 1
        criteria   = { ocsf_finding_criteria_json = "{}" }
        action     = { type = "EXTERNAL_INTEGRATION", finding_fields_update = { status_id = 3 } }
      }
    }
  }

  expect_failures = [var.automation_rules]
}

run "rule_bad_connector_arn" {
  command = plan

  variables {
    automation_rules = {
      "ticket-critical" = {
        rule_order = 1
        criteria   = { ocsf_finding_criteria_json = "{}" }
        action = {
          type                               = "EXTERNAL_INTEGRATION"
          external_integration_configuration = { connector_arn = "jira-main" }
        }
      }
    }
  }

  expect_failures = [var.automation_rules]
}

# V11
run "connector_short_key" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jm = { connector_provider = { jira_cloud = { project_key = "SEC" } } }
    }
  }

  expect_failures = [var.connectors]
}

# V12
run "connector_no_provider" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jira-main = { connector_provider = {} }
    }
  }

  expect_failures = [var.connectors]
}

run "connector_two_providers" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jira-main = {
        connector_provider = {
          jira_cloud = { project_key = "SEC" }
          service_now = {
            instance_name = "example-instance"
            secret_arn    = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:snow-AbCdEf"
          }
        }
      }
    }
  }

  expect_failures = [var.connectors]
}

# V13
run "connector_jira_empty_project_key" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jira-main = { connector_provider = { jira_cloud = { project_key = "" } } }
    }
  }

  expect_failures = [var.connectors]
}

# V14 (B7)
run "connector_service_now_bad_secret_arn" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      snow-itsm = {
        connector_provider = {
          service_now = {
            instance_name = "example-instance"
            secret_arn    = "arn:aws:ssm:eu-west-1:111122223333:parameter/snow"
          }
        }
      }
    }
  }

  expect_failures = [var.connectors]
}

# V15 (B7)
run "connector_azure_bad_config_connector_arn" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      azure-sub = {
        connector_provider = {
          azure = {
            aws_config_connector_arn = "config-connector-abc"
            azure_regions            = ["westeurope"]
            scope_configuration      = { scope_type = "TENANT" }
          }
        }
      }
    }
  }

  expect_failures = [var.connectors]
}

run "connector_azure_tenant_with_values" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      azure-tenant = {
        connector_provider = {
          azure = {
            aws_config_connector_arn = "arn:aws:config:eu-west-1:111122223333:connector/abc"
            azure_regions            = ["westeurope"]
            scope_configuration      = { scope_type = "TENANT", scope_values = ["00000000-0000-0000-0000-000000000000"] }
          }
        }
      }
    }
  }

  expect_failures = [var.connectors]
}

run "connector_azure_subscription_without_values" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      azure-sub = {
        connector_provider = {
          azure = {
            aws_config_connector_arn = "arn:aws:config:eu-west-1:111122223333:connector/abc"
            azure_regions            = ["westeurope"]
            scope_configuration      = { scope_type = "SUBSCRIPTION" }
          }
        }
      }
    }
  }

  expect_failures = [var.connectors]
}

run "connector_tags_too_many" {
  command = plan

  variables {
    aggregator  = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
    connectors = {
      jira-main = {
        connector_provider = { jira_cloud = { project_key = "SEC" } }
        tags               = { for i in range(43) : "key${i}" => "value" }
      }
    }
  }

  expect_failures = [var.connectors]
}

# V16 is retired: kms_key_arn is required and non-null (standard 03.3). A null or missing value is
# rejected by Terraform itself (not testable with expect_failures); an empty value fails V17.
run "kms_key_empty" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

# V17
run "kms_key_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/securityhub"
  }

  expect_failures = [var.kms_key_arn]
}
