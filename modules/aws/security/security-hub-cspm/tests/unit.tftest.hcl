mock_provider "aws" {
  mock_resource "aws_securityhub_account" {
    defaults = {
      id  = "123456789012"
      arn = "arn:aws:securityhub:us-east-1:123456789012:hub/default"
    }
  }

  mock_resource "aws_securityhub_configuration_policy" {
    defaults = {
      id  = "a1b2c3d4-5678-90ab-cdef-111111111111"
      arn = "arn:aws:securityhub:us-east-1:123456789012:configuration-policy/a1b2c3d4-5678-90ab-cdef-111111111111"
    }
  }

  mock_resource "aws_securityhub_finding_aggregator" {
    defaults = {
      arn = "arn:aws:securityhub:us-east-1:123456789012:finding-aggregator/a1b2c3d4-5678-90ab-cdef-222222222222"
    }
  }
}

variables {
  application = "security"
  environment = "dev"
  name        = "cspm"
}

# ---------------------------------------------------------------------------
# Baseline (standard 07)
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_securityhub_account.this.enable_default_standards == false
    error_message = "Default standards must be off by default."
  }

  assert {
    condition     = aws_securityhub_account.this.auto_enable_controls == true
    error_message = "auto_enable_controls must default to true."
  }

  assert {
    condition = (
      length(aws_securityhub_standards_subscription.this) == 0 &&
      length(aws_securityhub_standards_control.this) == 0 &&
      length(aws_securityhub_member.this) == 0 &&
      length(aws_securityhub_organization_admin_account.this) == 0 &&
      length(aws_securityhub_organization_configuration.this) == 0 &&
      length(aws_securityhub_finding_aggregator.this) == 0 &&
      length(aws_securityhub_configuration_policy.this) == 0 &&
      length(aws_securityhub_configuration_policy_association.this) == 0
    )
    error_message = "Only the account resource may be created by default."
  }

  assert {
    condition     = output.id == "123456789012" && output.arn == "arn:aws:securityhub:us-east-1:123456789012:hub/default"
    error_message = "id and arn must come from the account resource."
  }

  assert {
    condition = (
      output.name == "security-dev-cspm" &&
      output.organization_admin_account_id == null &&
      output.organization_configuration_type == null &&
      output.finding_aggregator_arn == null &&
      output.standards_subscription_arns == {} &&
      output.control_override_ids == {} &&
      output.configuration_policy_ids == {} &&
      output.configuration_policy_arns == {} &&
      output.member_ids == {}
    )
    error_message = "Optional outputs must be null or empty by default."
  }
}

# B2 caller_tags and B3 tag_precedence: not applicable. No resource in this module has a tags
# argument in provider v6.75.0 (spec OQ-9), so the module declares no tags input.

run "environment_label_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_label_dev" {
  command = apply

  variables {
    environment = "dev"
    standards   = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
  }

  assert {
    condition     = aws_securityhub_account.this.enable_default_standards == false && length(aws_securityhub_standards_subscription.this) == 1
    error_message = "dev must use the same defaults as every environment."
  }
}

run "environment_label_prod" {
  command = apply

  variables {
    environment = "prod"
    standards   = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
  }

  assert {
    condition     = aws_securityhub_account.this.enable_default_standards == false && length(aws_securityhub_standards_subscription.this) == 1
    error_message = "prod must use the same defaults as dev."
  }

  assert {
    condition     = output.name == "security-prod-cspm" && run.environment_label_dev.name == "security-dev-cspm"
    error_message = "dev and prod may differ only in labels."
  }

  assert {
    condition     = keys(output.standards_subscription_arns) == keys(run.environment_label_dev.standards_subscription_arns)
    error_message = "dev and prod must subscribe to the same standards."
  }
}

run "long_name" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      configuration_policies = {
        "${join("", [for index in range(129) : "p"])}" = { service_enabled = false }
      }
    }
  }

  expect_failures = [var.organization]
}

# B6 kms_key: not applicable. Security Hub CSPM has no customer managed key argument, so the module
# declares no kms_key_arn; this run plans with no key input.
run "kms_not_applicable" {
  command = plan

  assert {
    condition     = aws_securityhub_account.this.enable_default_standards == false
    error_message = "The module must plan without any key input."
  }
}

run "integration_contracts_bad_standards_arn" {
  command = plan

  variables {
    standards = ["arn:aws:securityhub:us-east-1::standard/aws-foundational-security-best-practices"]
  }

  expect_failures = [var.standards]
}

run "integration_contracts_bad_member_account" {
  command = plan

  variables {
    members = {
      "12345678901" = { email = "security@example.com" }
    }
  }

  expect_failures = [var.members]
}

# B8 alarms and B9 role: not applicable (no CloudWatch metric documented, no role created).

# ---------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------

run "standards_one" {
  command = apply

  variables {
    account   = { control_finding_generator = "SECURITY_CONTROL" }
    standards = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
  }

  assert {
    condition     = aws_securityhub_standards_subscription.this["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"].standards_arn == "arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"
    error_message = "The subscription must be keyed by standards ARN."
  }

  assert {
    condition     = keys(output.standards_subscription_arns) == ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
    error_message = "standards_subscription_arns must be keyed by standards ARN."
  }

  assert {
    condition     = aws_securityhub_account.this.enable_default_standards == false && aws_securityhub_account.this.control_finding_generator == "SECURITY_CONTROL"
    error_message = "Account settings must be passed through."
  }
}

run "ruleset_standard" {
  command = plan

  variables {
    standards = ["arn:aws:securityhub:::ruleset/cis-aws-foundations-benchmark/v/1.2.0"]
  }

  assert {
    condition     = length(aws_securityhub_standards_subscription.this) == 1
    error_message = "The ruleset/ standards ARN form must be accepted."
  }
}

run "control_disable" {
  command = apply

  variables {
    standards = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
    control_overrides = {
      "arn:aws:securityhub:us-east-1:123456789012:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6" = {
        control_status  = "DISABLED"
        disabled_reason = "Hardware MFA for root is handled by the organization root-access feature."
      }
    }
  }

  assert {
    condition = (
      aws_securityhub_standards_control.this["arn:aws:securityhub:us-east-1:123456789012:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6"].control_status == "DISABLED" &&
      aws_securityhub_standards_control.this["arn:aws:securityhub:us-east-1:123456789012:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6"].disabled_reason == "Hardware MFA for root is handled by the organization root-access feature."
    )
    error_message = "The control override must carry status and reason."
  }

  assert {
    condition     = keys(output.control_override_ids) == ["arn:aws:securityhub:us-east-1:123456789012:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6"]
    error_message = "control_override_ids must be keyed by control ARN."
  }
}

run "control_provider_doc_form" {
  command = plan

  variables {
    standards = ["arn:aws:securityhub:::ruleset/cis-aws-foundations-benchmark/v/1.2.0"]
    control_overrides = {
      "arn:aws:securityhub:us-east-1:111111111111:control/cis-aws-foundations-benchmark/v/1.2.0/1.10" = { control_status = "ENABLED" }
    }
  }

  assert {
    condition     = aws_securityhub_standards_control.this["arn:aws:securityhub:us-east-1:111111111111:control/cis-aws-foundations-benchmark/v/1.2.0/1.10"].control_status == "ENABLED"
    error_message = "The provider docs control ARN form must be accepted."
  }
}

run "central_config" {
  command = apply

  variables {
    organization = {
      configuration = {
        configuration_type = "CENTRAL"
      }
      finding_aggregator = {
        linking_mode      = "SPECIFIED_REGIONS"
        specified_regions = ["eu-west-1", "us-west-2"]
      }
      configuration_policies = {
        baseline = {
          description                  = "Baseline for workload OUs."
          service_enabled              = true
          enabled_standard_arns        = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
          disabled_control_identifiers = []
        }
      }
      policy_associations = {
        "ou-abcd-12345678" = "baseline"
      }
    }
  }

  assert {
    condition = (
      aws_securityhub_organization_configuration.this[0].auto_enable == false &&
      aws_securityhub_organization_configuration.this[0].auto_enable_standards == "NONE" &&
      aws_securityhub_organization_configuration.this[0].organization_configuration[0].configuration_type == "CENTRAL"
    )
    error_message = "CENTRAL must be planned with auto_enable = false and auto_enable_standards = NONE."
  }

  assert {
    condition     = aws_securityhub_finding_aggregator.this[0].linking_mode == "SPECIFIED_REGIONS" && length(aws_securityhub_finding_aggregator.this[0].specified_regions) == 2
    error_message = "The aggregator must link the specified Regions."
  }

  assert {
    condition = (
      aws_securityhub_configuration_policy.this["baseline"].name == "baseline" &&
      aws_securityhub_configuration_policy.this["baseline"].configuration_policy[0].service_enabled == true &&
      length(aws_securityhub_configuration_policy.this["baseline"].configuration_policy[0].security_controls_configuration) == 1
    )
    error_message = "The enabled policy must carry its standards and controls block."
  }

  assert {
    condition     = aws_securityhub_configuration_policy_association.this["ou-abcd-12345678"].policy_id == "a1b2c3d4-5678-90ab-cdef-111111111111"
    error_message = "A policy key must resolve to the policy UUID."
  }

  assert {
    condition = (
      output.organization_configuration_type == "CENTRAL" &&
      output.finding_aggregator_arn == "arn:aws:securityhub:us-east-1:123456789012:finding-aggregator/a1b2c3d4-5678-90ab-cdef-222222222222" &&
      output.configuration_policy_ids == { baseline = "a1b2c3d4-5678-90ab-cdef-111111111111" }
    )
    error_message = "Organization outputs must be read back."
  }
}

run "central_disabled_policy_and_self_managed" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      configuration_policies = {
        off = { service_enabled = false }
      }
      policy_associations = {
        "r-abcd"           = "off"
        "123456789012"     = "SELF_MANAGED_SECURITY_HUB"
        "210987654321"     = "0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
        "ou-abcd-87654321" = "arn:aws:securityhub:us-east-1:123456789012:configuration-policy/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
      }
    }
  }

  assert {
    condition     = length(aws_securityhub_configuration_policy.this["off"].configuration_policy[0].security_controls_configuration) == 0
    error_message = "A disabled policy must carry no controls block."
  }

  assert {
    condition = (
      aws_securityhub_configuration_policy_association.this["123456789012"].policy_id == "SELF_MANAGED_SECURITY_HUB" &&
      aws_securityhub_configuration_policy_association.this["210987654321"].policy_id == "0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
    )
    error_message = "SELF_MANAGED_SECURITY_HUB and policy UUIDs must be passed through."
  }

  assert {
    condition     = aws_securityhub_configuration_policy_association.this["ou-abcd-87654321"].policy_id == "0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
    error_message = "A configuration policy ARN must be sent as its UUID, the form the provider reads back."
  }
}

run "delegated_admin" {
  command = apply

  variables {
    organization = { delegated_admin_account_id = "210987654321" }
  }

  assert {
    condition     = aws_securityhub_organization_admin_account.this[0].admin_account_id == "210987654321" && output.organization_admin_account_id == "210987654321"
    error_message = "The delegated administrator must be designated and read back."
  }
}

run "local_members" {
  command = apply

  variables {
    organization = { configuration = { configuration_type = "LOCAL" } }
    members = {
      "111111111111" = { email = "security+a@example.com" }
      "222222222222" = { email = "security+b@example.com", invite = false }
    }
  }

  assert {
    condition = (
      aws_securityhub_organization_configuration.this[0].organization_configuration[0].configuration_type == "LOCAL" &&
      aws_securityhub_organization_configuration.this[0].auto_enable == false &&
      aws_securityhub_organization_configuration.this[0].auto_enable_standards == "NONE"
    )
    error_message = "LOCAL must use the module defaults auto_enable = false and auto_enable_standards = NONE."
  }

  assert {
    condition     = aws_securityhub_member.this["111111111111"].invite == true && aws_securityhub_member.this["222222222222"].invite == false
    error_message = "invite must default to true and be overridable."
  }

  assert {
    condition     = keys(output.member_ids) == ["111111111111", "222222222222"]
    error_message = "member_ids must be keyed by account ID."
  }
}

# ---------------------------------------------------------------------------
# Negative runs (standard 08 section 8.9), one or more per validation block
# ---------------------------------------------------------------------------

run "application_invalid" {
  command = plan

  variables {
    application = "Security Team"
  }

  expect_failures = [var.application]
}

run "name_invalid" {
  command = plan

  variables {
    name = "cspm_main"
  }

  expect_failures = [var.name]
}

run "v1_bad_standards_arn_version" {
  command = plan

  variables {
    standards = ["arn:aws:securityhub:us-east-1::standards/pci-dss/3.2.1"]
  }

  expect_failures = [var.standards]
}

# Spec V2 (the override's standard is subscribed) is documented, not checked: a standard can be
# subscribed outside this module (enable_default_standards or another stack). The spec's
# "V2 invalid control ID" run is this one: a bare control ID instead of a control ARN.
run "v2_control_id_not_arn" {
  command = plan

  variables {
    control_overrides = {
      "IAM.1" = { control_status = "ENABLED" }
    }
  }

  expect_failures = [var.control_overrides]
}

run "v3_bad_control_arn" {
  command = plan

  variables {
    control_overrides = {
      "arn:aws:securityhub:us-east-1:12345:control/aws-foundational-security-best-practices/v/1.0.0/IAM.1" = { control_status = "ENABLED" }
    }
  }

  expect_failures = [var.control_overrides]
}

run "v4_bad_status" {
  command = plan

  variables {
    control_overrides = {
      "arn:aws:securityhub:us-east-1:123456789012:control/aws-foundational-security-best-practices/v/1.0.0/IAM.1" = { control_status = "SUPPRESSED" }
    }
  }

  expect_failures = [var.control_overrides]
}

run "v5_disabled_without_reason" {
  command = plan

  variables {
    control_overrides = {
      "arn:aws:securityhub:us-east-1:123456789012:control/aws-foundational-security-best-practices/v/1.0.0/IAM.1" = { control_status = "DISABLED" }
    }
  }

  expect_failures = [var.control_overrides]
}

run "v6_bad_generator" {
  command = plan

  variables {
    account = { control_finding_generator = "CONSOLIDATED" }
  }

  expect_failures = [var.account]
}

run "v7_bad_member_email" {
  command = plan

  variables {
    members = {
      "123456789012" = { email = "not-an-email" }
    }
  }

  expect_failures = [var.members]
}

run "v8_bad_delegated_admin" {
  command = plan

  variables {
    organization = { delegated_admin_account_id = "admin" }
  }

  expect_failures = [var.organization]
}

run "configuration_bad_type" {
  command = plan

  variables {
    organization = { configuration = { configuration_type = "HYBRID" } }
  }

  expect_failures = [var.organization]
}

run "v9_central_with_auto_enable" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL", auto_enable = true }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
    }
  }

  expect_failures = [var.organization]
}

run "v9_central_with_default_standards" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL", auto_enable_standards = "DEFAULT" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
    }
  }

  expect_failures = [var.organization]
}

run "v10_central_without_aggregator" {
  command = plan

  variables {
    organization = { configuration = { configuration_type = "CENTRAL" } }
  }

  expect_failures = [var.organization]
}

run "local_with_configuration_policy" {
  command = plan

  variables {
    organization = {
      configuration          = { configuration_type = "LOCAL" }
      configuration_policies = { off = { service_enabled = false } }
    }
  }

  expect_failures = [var.organization]
}

run "v12_enabled_policy_without_standards" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      configuration_policies = {
        baseline = { service_enabled = true, disabled_control_identifiers = [] }
      }
    }
  }

  expect_failures = [var.organization]
}

run "v12_policy_bad_standards_arn" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      configuration_policies = {
        baseline = {
          service_enabled              = true
          enabled_standard_arns        = ["aws-foundational-security-best-practices"]
          disabled_control_identifiers = []
        }
      }
    }
  }

  expect_failures = [var.organization]
}

run "v12_policy_both_control_lists" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      configuration_policies = {
        baseline = {
          service_enabled              = true
          enabled_standard_arns        = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
          enabled_control_identifiers  = ["IAM.1"]
          disabled_control_identifiers = ["IAM.6"]
        }
      }
    }
  }

  expect_failures = [var.organization]
}

run "v12_policy_neither_control_list" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      configuration_policies = {
        baseline = {
          service_enabled       = true
          enabled_standard_arns = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
        }
      }
    }
  }

  expect_failures = [var.organization]
}

run "v12_disabled_policy_with_standards" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      configuration_policies = {
        off = {
          service_enabled       = false
          enabled_standard_arns = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
        }
      }
    }
  }

  expect_failures = [var.organization]
}

run "v13_bad_target" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      policy_associations = {
        "SELF_MANAGED_SECURITY_HUB" = "SELF_MANAGED_SECURITY_HUB"
      }
    }
  }

  expect_failures = [var.organization]
}

run "v13_bad_policy_arn_resource" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      policy_associations = {
        "ou-abcd-12345678" = "arn:aws:securityhub:us-east-1:123456789012:hub/default"
      }
    }
  }

  expect_failures = [var.organization]
}

run "v13_bad_policy_reference" {
  command = plan

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      policy_associations = {
        "ou-abcd-12345678" = "missing-policy"
      }
    }
  }

  expect_failures = [var.organization]
}

run "v14_bad_linking_mode" {
  command = plan

  variables {
    organization = { finding_aggregator = { linking_mode = "SOME_REGIONS" } }
  }

  expect_failures = [var.organization]
}

run "v15_specified_regions_missing" {
  command = plan

  variables {
    organization = { finding_aggregator = { linking_mode = "SPECIFIED_REGIONS" } }
  }

  expect_failures = [var.organization]
}

run "v15_all_regions_with_regions" {
  command = plan

  variables {
    organization = { finding_aggregator = { linking_mode = "ALL_REGIONS", specified_regions = ["eu-west-1"] } }
  }

  expect_failures = [var.organization]
}

run "v15_bad_region_code" {
  command = plan

  variables {
    organization = { finding_aggregator = { linking_mode = "SPECIFIED_REGIONS", specified_regions = ["Ireland"] } }
  }

  expect_failures = [var.organization]
}

# "#" is not in the AWS character set for a configuration policy name.
run "v16_bad_policy_name_characters" {
  command = plan

  variables {
    organization = {
      configuration          = { configuration_type = "CENTRAL" }
      finding_aggregator     = { linking_mode = "ALL_REGIONS" }
      configuration_policies = { "baseline#prod" = { service_enabled = false } }
    }
  }

  expect_failures = [var.organization]
}

run "v16_blank_policy_name" {
  command = plan

  variables {
    organization = {
      configuration          = { configuration_type = "CENTRAL" }
      finding_aggregator     = { linking_mode = "ALL_REGIONS" }
      configuration_policies = { "   " = { service_enabled = false } }
    }
  }

  expect_failures = [var.organization]
}

# "/", "!" and "*" are in the AWS character set, so these names plan.
run "v16_policy_name_aws_characters" {
  command = apply

  variables {
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "ALL_REGIONS" }
      configuration_policies = {
        "baseline/prod"   = { service_enabled = false }
        "Org baseline!*." = { service_enabled = false }
      }
      policy_associations = { "ou-abcd-12345678" = "baseline/prod" }
    }
  }

  assert {
    condition     = aws_securityhub_configuration_policy.this["baseline/prod"].name == "baseline/prod" && aws_securityhub_configuration_policy.this["Org baseline!*."].name == "Org baseline!*."
    error_message = "A policy name with / ! * . and space must plan as given."
  }

  assert {
    condition     = aws_securityhub_configuration_policy_association.this["ou-abcd-12345678"].policy_id == "a1b2c3d4-5678-90ab-cdef-111111111111"
    error_message = "The association resolves the baseline/prod key to its policy UUID."
  }
}
