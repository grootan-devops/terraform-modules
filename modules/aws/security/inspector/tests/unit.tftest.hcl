variables {
  application = "shop"
  environment = "dev"
  name        = "scan"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
  mock_resource "aws_inspector2_filter" {
    defaults = { arn = "arn:aws:inspector2:us-east-1:111122223333:owner/111122223333/filter/0123456789abcdef" }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_inspector2_enabler.this[0].account_ids == toset(["111122223333"]) && aws_inspector2_enabler.this[0].resource_types == toset(["EC2", "ECR", "LAMBDA"])
    error_message = "This account must be scanned."
  }

  assert {
    condition     = length(aws_inspector2_delegated_admin_account.this) + length(aws_inspector2_member_association.this) + length(aws_inspector2_enabler.member) + length(aws_inspector2_organization_configuration.this) + length(aws_inspector2_filter.this) + length(aws_cloudcontrolapi_resource.cis_scan) + length(terraform_data.cis_scan) == 0 && length(output.filter_arns) == 0
    error_message = "Nothing else may exist."
  }
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = aws_inspector2_enabler.this[0].resource_types == toset(["EC2", "ECR", "LAMBDA"]) && local.rendered_name == "shop-staging-scan"
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_inspector2_enabler.this[0].resource_types == toset(["EC2", "ECR", "LAMBDA"]) && local.rendered_name == "shop-prod-scan"
    error_message = "The environment must only change the name."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_space" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_space" {
  command = plan

  variables {
    name = "my shop"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%53s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 62
    error_message = "62 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%54s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "delegated_admin" {
  command = plan

  variables {
    delegated_admin_account_id = "444455556666"
  }

  assert {
    condition     = aws_inspector2_delegated_admin_account.this[0].account_id == "444455556666"
    error_message = "The account must become the administrator."
  }
}

run "delegated_admin_account_id_bad" {
  command = plan

  variables {
    delegated_admin_account_id = "123"
  }

  expect_failures = [var.delegated_admin_account_id]
}

run "management_account" {
  command = plan

  variables {
    scan_types                 = []
    delegated_admin_account_id = "444455556666"
  }

  assert {
    condition     = length(aws_inspector2_enabler.this) == 0 && length(aws_inspector2_delegated_admin_account.this) == 1
    error_message = "Only the administrator must be named."
  }
}

run "scan_types_all" {
  command = plan

  variables {
    scan_types = ["EC2", "ECR", "LAMBDA", "LAMBDA_CODE", "CODE_REPOSITORY"]
  }

  assert {
    condition     = aws_inspector2_enabler.this[0].resource_types == toset(["EC2", "ECR", "LAMBDA", "LAMBDA_CODE", "CODE_REPOSITORY"])
    error_message = "Every type must be accepted."
  }
}

run "scan_types_unknown" {
  command = plan

  variables {
    scan_types = ["S3"]
  }

  expect_failures = [var.scan_types]
}

run "scan_types_null_type" {
  command = plan

  variables {
    scan_types = ["EC2", null]
  }

  expect_failures = [var.scan_types]
}

run "scan_types_code_without_lambda" {
  command = plan

  variables {
    scan_types = ["LAMBDA_CODE"]
  }

  expect_failures = [var.scan_types]
}

run "new_account_scan_types_unknown" {
  command = plan

  variables {
    new_account_scan_types = ["S3"]
  }

  expect_failures = [var.new_account_scan_types]
}

run "new_account_scan_types_null_type" {
  command = plan

  variables {
    new_account_scan_types = ["EC2", null]
  }

  expect_failures = [var.new_account_scan_types]
}

run "new_account_scan_types_code_without_lambda" {
  command = plan

  variables {
    new_account_scan_types = ["LAMBDA_CODE"]
  }

  expect_failures = [var.new_account_scan_types]
}

run "new_account_scan_types_not_scanning" {
  command = plan

  variables {
    scan_types             = []
    new_account_scan_types = ["EC2"]
  }

  expect_failures = [var.new_account_scan_types]
}

run "members" {
  command = plan

  variables {
    members = { "444455556666" = ["EC2", "ECR"], "777788889999" = [] }
  }

  assert {
    condition     = keys(aws_inspector2_member_association.this) == ["444455556666", "777788889999"] && aws_inspector2_member_association.this["444455556666"].account_id == "444455556666"
    error_message = "Each member must be added."
  }

  assert {
    condition     = keys(aws_inspector2_enabler.member) == ["444455556666"] && aws_inspector2_enabler.member["444455556666"].account_ids == toset(["444455556666"]) && aws_inspector2_enabler.member["444455556666"].resource_types == toset(["EC2", "ECR"])
    error_message = "Only a member with scan types must be scanned."
  }
}

run "members_bad_id" {
  command = plan

  variables {
    members = { "123" = ["EC2"] }
  }

  expect_failures = [var.members]
}

run "members_null_entry" {
  command = plan

  variables {
    members = { "444455556666" = null }
  }

  expect_failures = [var.members]
}

run "members_unknown_type" {
  command = plan

  variables {
    members = { "444455556666" = ["S3"] }
  }

  expect_failures = [var.members]
}

run "members_code_without_lambda" {
  command = plan

  variables {
    members = { "444455556666" = ["LAMBDA_CODE"] }
  }

  expect_failures = [var.members]
}

run "members_null_type" {
  command = plan

  variables {
    members = { "444455556666" = [null] }
  }

  expect_failures = [var.members]
}

run "members_not_scanning" {
  command = plan

  variables {
    scan_types = []
    members    = { "444455556666" = ["EC2"] }
  }

  expect_failures = [var.members]
}

run "members_this_account" {
  command = plan

  variables {
    members = { "111122223333" = ["EC2"] }
  }

  expect_failures = [aws_inspector2_member_association.this["111122223333"]]
}

run "new_accounts_some" {
  command = plan

  variables {
    new_account_scan_types = ["EC2", "LAMBDA"]
  }

  assert {
    condition     = aws_inspector2_organization_configuration.this[0].auto_enable[0].ec2 && !aws_inspector2_organization_configuration.this[0].auto_enable[0].ecr && aws_inspector2_organization_configuration.this[0].auto_enable[0].lambda && !aws_inspector2_organization_configuration.this[0].auto_enable[0].lambda_code && !aws_inspector2_organization_configuration.this[0].auto_enable[0].code_repository
    error_message = "Only the given types must be on."
  }
}

run "new_accounts_others" {
  command = plan

  variables {
    new_account_scan_types = ["ECR", "LAMBDA", "LAMBDA_CODE", "CODE_REPOSITORY"]
  }

  assert {
    condition     = !aws_inspector2_organization_configuration.this[0].auto_enable[0].ec2 && aws_inspector2_organization_configuration.this[0].auto_enable[0].ecr && aws_inspector2_organization_configuration.this[0].auto_enable[0].lambda && aws_inspector2_organization_configuration.this[0].auto_enable[0].lambda_code && aws_inspector2_organization_configuration.this[0].auto_enable[0].code_repository
    error_message = "Only the given types must be on."
  }
}

run "new_accounts_none" {
  command = plan

  variables {
    new_account_scan_types = []
  }

  assert {
    condition     = !aws_inspector2_organization_configuration.this[0].auto_enable[0].ec2 && !aws_inspector2_organization_configuration.this[0].auto_enable[0].ecr && !aws_inspector2_organization_configuration.this[0].auto_enable[0].lambda && !aws_inspector2_organization_configuration.this[0].auto_enable[0].lambda_code && !aws_inspector2_organization_configuration.this[0].auto_enable[0].code_repository
    error_message = "An empty set must turn every type off."
  }
}

run "filters_every_field" {
  command = plan

  variables {
    filters = {
      all = {
        match = {
          aws_account_id                     = [{ value = "x-aws_account_id", comparison = "PREFIX" }]
          code_repository_project_name       = [{ value = "x-code_repository_project_name", comparison = "PREFIX" }]
          code_repository_provider_type      = [{ value = "x-code_repository_provider_type", comparison = "PREFIX" }]
          code_vulnerability_detector_name   = [{ value = "x-code_vulnerability_detector_name", comparison = "PREFIX" }]
          code_vulnerability_detector_tags   = [{ value = "x-code_vulnerability_detector_tags", comparison = "PREFIX" }]
          code_vulnerability_file_path       = [{ value = "x-code_vulnerability_file_path", comparison = "PREFIX" }]
          component_id                       = [{ value = "x-component_id", comparison = "PREFIX" }]
          component_type                     = [{ value = "x-component_type", comparison = "PREFIX" }]
          ec2_instance_image_id              = [{ value = "x-ec2_instance_image_id", comparison = "PREFIX" }]
          ec2_instance_subnet_id             = [{ value = "x-ec2_instance_subnet_id", comparison = "PREFIX" }]
          ec2_instance_vpc_id                = [{ value = "x-ec2_instance_vpc_id", comparison = "PREFIX" }]
          ecr_image_architecture             = [{ value = "x-ecr_image_architecture", comparison = "PREFIX" }]
          ecr_image_hash                     = [{ value = "x-ecr_image_hash", comparison = "PREFIX" }]
          ecr_image_in_use_count             = [{ min = 1, max = 5 }]
          ecr_image_last_in_use_at           = [{ start = "2026-01-01T00:00:00Z", end = "2026-02-01T00:00:00Z" }]
          ecr_image_pushed_at                = [{ start = "2026-01-01T00:00:00Z", end = "2026-02-01T00:00:00Z" }]
          ecr_image_registry                 = [{ value = "x-ecr_image_registry", comparison = "PREFIX" }]
          ecr_image_repository_name          = [{ value = "x-ecr_image_repository_name", comparison = "PREFIX" }]
          ecr_image_tags                     = [{ value = "x-ecr_image_tags", comparison = "PREFIX" }]
          epss_score                         = [{ min = 1, max = 5 }]
          exploit_available                  = [{ value = "x-exploit_available", comparison = "PREFIX" }]
          finding_arn                        = [{ value = "x-finding_arn", comparison = "PREFIX" }]
          finding_status                     = [{ value = "x-finding_status", comparison = "PREFIX" }]
          finding_type                       = [{ value = "x-finding_type", comparison = "PREFIX" }]
          first_observed_at                  = [{ start = "2026-01-01T00:00:00Z", end = "2026-02-01T00:00:00Z" }]
          fix_available                      = [{ value = "x-fix_available", comparison = "PREFIX" }]
          inspector_score                    = [{ min = 1, max = 5 }]
          lambda_function_execution_role_arn = [{ value = "x-lambda_function_execution_role_arn", comparison = "PREFIX" }]
          lambda_function_last_modified_at   = [{ start = "2026-01-01T00:00:00Z", end = "2026-02-01T00:00:00Z" }]
          lambda_function_layers             = [{ value = "x-lambda_function_layers", comparison = "PREFIX" }]
          lambda_function_name               = [{ value = "x-lambda_function_name", comparison = "PREFIX" }]
          lambda_function_runtime            = [{ value = "x-lambda_function_runtime", comparison = "PREFIX" }]
          last_observed_at                   = [{ start = "2026-01-01T00:00:00Z", end = "2026-02-01T00:00:00Z" }]
          network_protocol                   = [{ value = "x-network_protocol", comparison = "PREFIX" }]
          port_range                         = [{ min = 22, max = 443 }]
          related_vulnerabilities            = [{ value = "x-related_vulnerabilities", comparison = "PREFIX" }]
          resource_id                        = [{ value = "x-resource_id", comparison = "PREFIX" }]
          resource_tags                      = [{ key = "k", value = "v" }]
          resource_type                      = [{ value = "x-resource_type", comparison = "PREFIX" }]
          severity                           = [{ value = "x-severity", comparison = "PREFIX" }]
          title                              = [{ value = "x-title", comparison = "PREFIX" }]
          updated_at                         = [{ start = "2026-01-01T00:00:00Z", end = "2026-02-01T00:00:00Z" }]
          vendor_severity                    = [{ value = "x-vendor_severity", comparison = "PREFIX" }]
          vulnerability_id                   = [{ value = "x-vulnerability_id", comparison = "PREFIX" }]
          vulnerability_source               = [{ value = "x-vulnerability_source", comparison = "PREFIX" }]
        }
      }
    }
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].aws_account_id).value == "x-aws_account_id" && one(aws_inspector2_filter.this["all"].filter_criteria[0].aws_account_id).comparison == "PREFIX"
    error_message = "match.aws_account_id must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].code_repository_project_name).value == "x-code_repository_project_name" && one(aws_inspector2_filter.this["all"].filter_criteria[0].code_repository_project_name).comparison == "PREFIX"
    error_message = "match.code_repository_project_name must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].code_repository_provider_type).value == "x-code_repository_provider_type" && one(aws_inspector2_filter.this["all"].filter_criteria[0].code_repository_provider_type).comparison == "PREFIX"
    error_message = "match.code_repository_provider_type must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].code_vulnerability_detector_name).value == "x-code_vulnerability_detector_name" && one(aws_inspector2_filter.this["all"].filter_criteria[0].code_vulnerability_detector_name).comparison == "PREFIX"
    error_message = "match.code_vulnerability_detector_name must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].code_vulnerability_detector_tags).value == "x-code_vulnerability_detector_tags" && one(aws_inspector2_filter.this["all"].filter_criteria[0].code_vulnerability_detector_tags).comparison == "PREFIX"
    error_message = "match.code_vulnerability_detector_tags must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].code_vulnerability_file_path).value == "x-code_vulnerability_file_path" && one(aws_inspector2_filter.this["all"].filter_criteria[0].code_vulnerability_file_path).comparison == "PREFIX"
    error_message = "match.code_vulnerability_file_path must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].component_id).value == "x-component_id" && one(aws_inspector2_filter.this["all"].filter_criteria[0].component_id).comparison == "PREFIX"
    error_message = "match.component_id must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].component_type).value == "x-component_type" && one(aws_inspector2_filter.this["all"].filter_criteria[0].component_type).comparison == "PREFIX"
    error_message = "match.component_type must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ec2_instance_image_id).value == "x-ec2_instance_image_id" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ec2_instance_image_id).comparison == "PREFIX"
    error_message = "match.ec2_instance_image_id must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ec2_instance_subnet_id).value == "x-ec2_instance_subnet_id" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ec2_instance_subnet_id).comparison == "PREFIX"
    error_message = "match.ec2_instance_subnet_id must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ec2_instance_vpc_id).value == "x-ec2_instance_vpc_id" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ec2_instance_vpc_id).comparison == "PREFIX"
    error_message = "match.ec2_instance_vpc_id must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_architecture).value == "x-ecr_image_architecture" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_architecture).comparison == "PREFIX"
    error_message = "match.ecr_image_architecture must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_hash).value == "x-ecr_image_hash" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_hash).comparison == "PREFIX"
    error_message = "match.ecr_image_hash must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_in_use_count).lower_inclusive == 1 && one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_in_use_count).upper_inclusive == 5
    error_message = "match.ecr_image_in_use_count must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_last_in_use_at).start_inclusive == "2026-01-01T00:00:00Z" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_last_in_use_at).end_inclusive == "2026-02-01T00:00:00Z"
    error_message = "match.ecr_image_last_in_use_at must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_pushed_at).start_inclusive == "2026-01-01T00:00:00Z" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_pushed_at).end_inclusive == "2026-02-01T00:00:00Z"
    error_message = "match.ecr_image_pushed_at must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_registry).value == "x-ecr_image_registry" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_registry).comparison == "PREFIX"
    error_message = "match.ecr_image_registry must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_repository_name).value == "x-ecr_image_repository_name" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_repository_name).comparison == "PREFIX"
    error_message = "match.ecr_image_repository_name must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_tags).value == "x-ecr_image_tags" && one(aws_inspector2_filter.this["all"].filter_criteria[0].ecr_image_tags).comparison == "PREFIX"
    error_message = "match.ecr_image_tags must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].epss_score).lower_inclusive == 1 && one(aws_inspector2_filter.this["all"].filter_criteria[0].epss_score).upper_inclusive == 5
    error_message = "match.epss_score must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].exploit_available).value == "x-exploit_available" && one(aws_inspector2_filter.this["all"].filter_criteria[0].exploit_available).comparison == "PREFIX"
    error_message = "match.exploit_available must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].finding_arn).value == "x-finding_arn" && one(aws_inspector2_filter.this["all"].filter_criteria[0].finding_arn).comparison == "PREFIX"
    error_message = "match.finding_arn must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].finding_status).value == "x-finding_status" && one(aws_inspector2_filter.this["all"].filter_criteria[0].finding_status).comparison == "PREFIX"
    error_message = "match.finding_status must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].finding_type).value == "x-finding_type" && one(aws_inspector2_filter.this["all"].filter_criteria[0].finding_type).comparison == "PREFIX"
    error_message = "match.finding_type must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].first_observed_at).start_inclusive == "2026-01-01T00:00:00Z" && one(aws_inspector2_filter.this["all"].filter_criteria[0].first_observed_at).end_inclusive == "2026-02-01T00:00:00Z"
    error_message = "match.first_observed_at must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].fix_available).value == "x-fix_available" && one(aws_inspector2_filter.this["all"].filter_criteria[0].fix_available).comparison == "PREFIX"
    error_message = "match.fix_available must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].inspector_score).lower_inclusive == 1 && one(aws_inspector2_filter.this["all"].filter_criteria[0].inspector_score).upper_inclusive == 5
    error_message = "match.inspector_score must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_execution_role_arn).value == "x-lambda_function_execution_role_arn" && one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_execution_role_arn).comparison == "PREFIX"
    error_message = "match.lambda_function_execution_role_arn must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_last_modified_at).start_inclusive == "2026-01-01T00:00:00Z" && one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_last_modified_at).end_inclusive == "2026-02-01T00:00:00Z"
    error_message = "match.lambda_function_last_modified_at must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_layers).value == "x-lambda_function_layers" && one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_layers).comparison == "PREFIX"
    error_message = "match.lambda_function_layers must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_name).value == "x-lambda_function_name" && one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_name).comparison == "PREFIX"
    error_message = "match.lambda_function_name must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_runtime).value == "x-lambda_function_runtime" && one(aws_inspector2_filter.this["all"].filter_criteria[0].lambda_function_runtime).comparison == "PREFIX"
    error_message = "match.lambda_function_runtime must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].last_observed_at).start_inclusive == "2026-01-01T00:00:00Z" && one(aws_inspector2_filter.this["all"].filter_criteria[0].last_observed_at).end_inclusive == "2026-02-01T00:00:00Z"
    error_message = "match.last_observed_at must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].network_protocol).value == "x-network_protocol" && one(aws_inspector2_filter.this["all"].filter_criteria[0].network_protocol).comparison == "PREFIX"
    error_message = "match.network_protocol must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].port_range).begin_inclusive == 22 && one(aws_inspector2_filter.this["all"].filter_criteria[0].port_range).end_inclusive == 443
    error_message = "match.port_range must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].related_vulnerabilities).value == "x-related_vulnerabilities" && one(aws_inspector2_filter.this["all"].filter_criteria[0].related_vulnerabilities).comparison == "PREFIX"
    error_message = "match.related_vulnerabilities must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].resource_id).value == "x-resource_id" && one(aws_inspector2_filter.this["all"].filter_criteria[0].resource_id).comparison == "PREFIX"
    error_message = "match.resource_id must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].resource_tags).key == "k" && one(aws_inspector2_filter.this["all"].filter_criteria[0].resource_tags).value == "v" && one(aws_inspector2_filter.this["all"].filter_criteria[0].resource_tags).comparison == "EQUALS"
    error_message = "match.resource_tags must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].resource_type).value == "x-resource_type" && one(aws_inspector2_filter.this["all"].filter_criteria[0].resource_type).comparison == "PREFIX"
    error_message = "match.resource_type must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].severity).value == "x-severity" && one(aws_inspector2_filter.this["all"].filter_criteria[0].severity).comparison == "PREFIX"
    error_message = "match.severity must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].title).value == "x-title" && one(aws_inspector2_filter.this["all"].filter_criteria[0].title).comparison == "PREFIX"
    error_message = "match.title must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].updated_at).start_inclusive == "2026-01-01T00:00:00Z" && one(aws_inspector2_filter.this["all"].filter_criteria[0].updated_at).end_inclusive == "2026-02-01T00:00:00Z"
    error_message = "match.updated_at must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].vendor_severity).value == "x-vendor_severity" && one(aws_inspector2_filter.this["all"].filter_criteria[0].vendor_severity).comparison == "PREFIX"
    error_message = "match.vendor_severity must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].vulnerability_id).value == "x-vulnerability_id" && one(aws_inspector2_filter.this["all"].filter_criteria[0].vulnerability_id).comparison == "PREFIX"
    error_message = "match.vulnerability_id must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["all"].filter_criteria[0].vulnerability_source).value == "x-vulnerability_source" && one(aws_inspector2_filter.this["all"].filter_criteria[0].vulnerability_source).comparison == "PREFIX"
    error_message = "match.vulnerability_source must reach the filter."
  }
}

run "filters_packages" {
  command = plan

  variables {
    filters = {
      old = {
        packages = [{
          architecture            = "architecture-1"
          file_path               = "file_path-1"
          name                    = "name-1"
          release                 = "release-1"
          source_lambda_layer_arn = "source_lambda_layer_arn-1"
          source_layer_hash       = "source_layer_hash-1"
          version                 = "version-1"
          epoch                   = 0
        }]
      }
    }
  }

  assert {
    condition     = one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).architecture[0].value == "architecture-1" && one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).architecture[0].comparison == "EQUALS"
    error_message = "packages.architecture must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).file_path[0].value == "file_path-1" && one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).file_path[0].comparison == "EQUALS"
    error_message = "packages.file_path must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).name[0].value == "name-1" && one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).name[0].comparison == "EQUALS"
    error_message = "packages.name must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).release[0].value == "release-1" && one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).release[0].comparison == "EQUALS"
    error_message = "packages.release must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).source_lambda_layer_arn[0].value == "source_lambda_layer_arn-1" && one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).source_lambda_layer_arn[0].comparison == "EQUALS"
    error_message = "packages.source_lambda_layer_arn must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).source_layer_hash[0].value == "source_layer_hash-1" && one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).source_layer_hash[0].comparison == "EQUALS"
    error_message = "packages.source_layer_hash must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).version[0].value == "version-1" && one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).version[0].comparison == "EQUALS"
    error_message = "packages.version must reach the filter."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).epoch[0].lower_inclusive == 0 && one(aws_inspector2_filter.this["old"].filter_criteria[0].vulnerable_packages).epoch[0].upper_inclusive == 0
    error_message = "packages.epoch must match one value."
  }
}

run "filters_package_name_only" {
  command = plan

  variables {
    filters = { p = { packages = [{ name = "openssl" }] } }
  }

  assert {
    condition     = alltrue([for field in ["architecture", "file_path", "release", "source_lambda_layer_arn", "source_layer_hash", "version", "epoch"] : length(one(aws_inspector2_filter.this["p"].filter_criteria[0].vulnerable_packages)[field]) == 0])
    error_message = "Fields that are not set must be left out."
  }
}

run "filters_defaults" {
  command = apply

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
  }

  assert {
    condition     = aws_inspector2_filter.this["low"].name == "shop-dev-scan-low" && aws_inspector2_filter.this["low"].action == "NONE" && aws_inspector2_filter.this["low"].description == null && aws_inspector2_filter.this["low"].reason == null && one(aws_inspector2_filter.this["low"].filter_criteria[0].severity).comparison == "EQUALS"
    error_message = "A filter must only save a view by default."
  }

  assert {
    condition     = aws_inspector2_filter.this["low"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-scan-low", ManagedBy = "Terraform" })
    error_message = "A filter must have the four tags."
  }
}

run "filters_output" {
  command = apply

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
  }

  assert {
    condition     = output.filter_arns == tomap({ low = "arn:aws:inspector2:us-east-1:111122223333:owner/111122223333/filter/0123456789abcdef" })
    error_message = "The output must give the ARN by key."
  }
}

run "filters_suppress" {
  command = plan

  variables {
    filters = { low = { description = "Low ones", reason = "Accepted", suppress = true, match = { severity = [{ value = "LOW" }] } } }
  }

  assert {
    condition     = aws_inspector2_filter.this["low"].action == "SUPPRESS" && aws_inspector2_filter.this["low"].reason == "Accepted" && aws_inspector2_filter.this["low"].description == "Low ones"
    error_message = "A suppression rule must hide findings and say why."
  }
}

run "tags_merge" {
  command = plan

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
    tags    = { Team = "sec", Name = "other" }
  }

  assert {
    condition     = aws_inspector2_filter.this["low"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-scan-low", ManagedBy = "Terraform", Team = "sec" })
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
    tags    = { for i in range(46) : "key${i}" => replace(format("%256s", ""), " ", "v") }
  }

  assert {
    condition     = length(aws_inspector2_filter.this["low"].tags) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
    tags    = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
    tags    = { "bad*key" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_key" {
  command = plan

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
    tags    = { (replace(format("%129s", ""), " ", "k")) = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
    tags    = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
    tags    = { a = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "tags_null_value" {
  command = plan

  variables {
    filters = { low = { match = { severity = [{ value = "LOW" }] } } }
    tags    = { a = null }
  }

  expect_failures = [var.tags]
}

run "filters_at_limits" {
  command = plan

  variables {
    filters = { xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx = { description = replace(format("%512s", ""), " ", "d"), reason = replace(format("%512s", ""), " ", "r"), match = { title = [for i in range(10) : { value = replace(format("%1024s", ""), " ", "t") }] }, packages = [for i in range(10) : { name = "p${i}" }] } }
  }

  assert {
    condition     = length(aws_inspector2_filter.this["xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"].name) == 63
    error_message = "Values at the limits must be accepted."
  }
}

run "filters_name_at_limit" {
  command = plan

  variables {
    filters = { xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx = { match = { severity = [{ value = "LOW" }] } } }
  }

  assert {
    condition     = length(aws_inspector2_filter.this["xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"].name) == 64
    error_message = "64 characters must be accepted."
  }
}

run "filters_null_entry" {
  command = plan

  variables {
    filters = { f = null }
  }

  expect_failures = [var.filters]
}

run "filters_bad_key" {
  command = plan

  variables {
    filters = { F = { match = { severity = [{ value = "LOW" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_name_too_long" {
  command = plan

  variables {
    filters = { xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx = { match = { severity = [{ value = "LOW" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_empty" {
  command = plan

  variables {
    filters = { f = {} }
  }

  expect_failures = [var.filters]
}

run "filters_long_description" {
  command = plan

  variables {
    filters = { f = { description = replace(format("%513s", ""), " ", "d"), match = { severity = [{ value = "LOW" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_empty_description" {
  command = plan

  variables {
    filters = { f = { description = "", match = { severity = [{ value = "LOW" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_long_reason" {
  command = plan

  variables {
    filters = { f = { reason = replace(format("%513s", ""), " ", "d"), match = { severity = [{ value = "LOW" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_empty_reason" {
  command = plan

  variables {
    filters = { f = { reason = "", match = { severity = [{ value = "LOW" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_suppress_without_reason" {
  command = plan

  variables {
    filters = { f = { suppress = true, match = { severity = [{ value = "LOW" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_unknown_field" {
  command = plan

  variables {
    filters = { f = { match = { color = [{ value = "x" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_no_rules" {
  command = plan

  variables {
    filters = { f = { match = { severity = [] } } }
  }

  expect_failures = [var.filters]
}

run "filters_too_many_rules" {
  command = plan

  variables {
    filters = { f = { match = { severity = [for i in range(11) : { value = "x${i}" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_too_many_packages" {
  command = plan

  variables {
    filters = { f = { packages = [for i in range(11) : { name = "x${i}" }] } }
  }

  expect_failures = [var.filters]
}

run "filters_null_field" {
  command = plan

  variables {
    filters = { f = { match = { severity = null } } }
  }

  expect_failures = [var.filters]
}

run "filters_text_without_value" {
  command = plan

  variables {
    filters = { f = { match = { severity = [{}] } } }
  }

  expect_failures = [var.filters]
}

run "filters_text_empty" {
  command = plan

  variables {
    filters = { f = { match = { severity = [{ value = "" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_text_too_long" {
  command = plan

  variables {
    filters = { f = { match = { title = [{ value = replace(format("%1025s", ""), " ", "x") }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_text_comparison" {
  command = plan

  variables {
    filters = { f = { match = { severity = [{ value = "LOW", comparison = "CONTAINS" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_tag_without_key" {
  command = plan

  variables {
    filters = { f = { match = { resource_tags = [{ value = "x" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_tag_without_value" {
  command = plan

  variables {
    filters = { f = { match = { resource_tags = [{ key = "x" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_tag_comparison" {
  command = plan

  variables {
    filters = { f = { match = { resource_tags = [{ key = "x", value = "y", comparison = "PREFIX" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_number_without_max" {
  command = plan

  variables {
    filters = { f = { match = { epss_score = [{ min = 1 }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_number_reversed" {
  command = plan

  variables {
    filters = { f = { match = { epss_score = [{ min = 2, max = 1 }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_port_without_min" {
  command = plan

  variables {
    filters = { f = { match = { port_range = [{ max = 22 }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_date_empty" {
  command = plan

  variables {
    filters = { f = { match = { updated_at = [{}] } } }
  }

  expect_failures = [var.filters]
}

run "filters_date_bad_start" {
  command = plan

  variables {
    filters = { f = { match = { updated_at = [{ start = "yesterday" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_date_bad_end" {
  command = plan

  variables {
    filters = { f = { match = { updated_at = [{ end = "today" }] } } }
  }

  expect_failures = [var.filters]
}

run "filters_package_empty" {
  command = plan

  variables {
    filters = { f = { packages = [{}] } }
  }

  expect_failures = [var.filters]
}

run "filters_date_open" {
  command = plan

  variables {
    filters = { a = { match = { updated_at = [{ start = "2026-01-01T00:00:00Z" }], first_observed_at = [{ end = "2026-01-01T00:00:00Z" }] } } }
  }

  assert {
    condition     = one(aws_inspector2_filter.this["a"].filter_criteria[0].updated_at).start_inclusive == "2026-01-01T00:00:00Z" && one(aws_inspector2_filter.this["a"].filter_criteria[0].first_observed_at).end_inclusive == "2026-01-01T00:00:00Z"
    error_message = "One side of a period must be enough."
  }
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    members                    = { "444455556666" = ["EC2"] }
    new_account_scan_types     = ["EC2"]
    delegated_admin_account_id = "444455556666"
    filters                    = { low = { match = { severity = [{ value = "LOW" }] } } }
    cis_scans                  = { servers = { instance_tags = { Cis = ["yes"] } } }
  }

  assert {
    condition     = length(aws_inspector2_delegated_admin_account.this) + length(aws_inspector2_member_association.this) + length(aws_inspector2_enabler.member) + length(aws_inspector2_organization_configuration.this) + length(aws_inspector2_filter.this) + length(aws_cloudcontrolapi_resource.cis_scan) == 6 && length(aws_inspector2_enabler.this) == 1
    error_message = "Every resource must exist."
  }
}

run "all_off" {
  state_key = "toggle"
  command   = apply

  assert {
    condition     = length(aws_inspector2_delegated_admin_account.this) + length(aws_inspector2_member_association.this) + length(aws_inspector2_enabler.member) + length(aws_inspector2_organization_configuration.this) + length(aws_inspector2_filter.this) + length(aws_cloudcontrolapi_resource.cis_scan) + length(terraform_data.cis_scan) == 0 && length(aws_inspector2_enabler.this) == 1
    error_message = "Everything optional must go away, and scanning must stay."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                       = null
    delegated_admin_account_id = null
    scan_types                 = null
    members                    = null
    new_account_scan_types     = null
    filters                    = null
    cis_scans                  = null
  }

  assert {
    condition     = length(aws_inspector2_delegated_admin_account.this) + length(aws_inspector2_member_association.this) + length(aws_inspector2_enabler.member) + length(aws_inspector2_organization_configuration.this) + length(aws_inspector2_filter.this) + length(aws_cloudcontrolapi_resource.cis_scan) + length(terraform_data.cis_scan) == 0 && aws_inspector2_enabler.this[0].resource_types == toset(["EC2", "ECR", "LAMBDA"])
    error_message = "Null must behave like not set."
  }
}

run "null_fields" {
  command = plan

  variables {
    filters = { low = { description = null, reason = null, suppress = null, packages = null, match = { severity = [{ value = "LOW", comparison = null, key = null, min = null, max = null, start = null, end = null }] } } }
  }

  assert {
    condition     = aws_inspector2_filter.this["low"].action == "NONE" && one(aws_inspector2_filter.this["low"].filter_criteria[0].severity).comparison == "EQUALS"
    error_message = "Null fields must behave like not set."
  }
}

run "cis_scan_with_defaults" {
  command = plan

  variables {
    tags      = { Team = "security" }
    cis_scans = { servers = { instance_tags = { Cis = ["yes"] } } }
  }

  assert {
    condition = aws_cloudcontrolapi_resource.cis_scan["servers"].type_name == "AWS::InspectorV2::CisScanConfiguration" && jsondecode(aws_cloudcontrolapi_resource.cis_scan["servers"].desired_state) == {
      ScanName      = "shop-dev-scan-servers"
      SecurityLevel = "LEVEL_1"
      Schedule      = { Weekly = { StartTime = { TimeOfDay = "03:00", TimeZone = "UTC" }, Days = ["SUN"] } }
      Targets       = { AccountIds = ["SELF"], TargetResourceTags = { Cis = ["yes"] } }
      Tags          = { Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-scan-servers", Team = "security" }
    }
    error_message = "A scan of this account must run each Sunday on level 1."
  }
}

run "cis_scans_every_field" {
  command = plan

  variables {
    cis_scans = {
      everywhere = { instance_tags = { Cis = ["yes", "always"], Role = ["web"] }, level = 2, every = "month", on_weekdays = ["FRIDAY"], time = "23:59", time_zone = "Europe/Berlin", accounts = ["ALL_ACCOUNTS"] }
      named      = { instance_tags = { Cis = ["yes"] }, every = "week", on_weekdays = ["WEDNESDAY", "MONDAY"], accounts = ["444455556666", "111122223333"] }
      daily      = { instance_tags = { Cis = ["yes"] }, every = "day", time = "00:00" }
      nulls      = { instance_tags = { Cis = ["yes"] }, level = null, every = null, on_weekdays = null, time = null, time_zone = null, accounts = null }
    }
  }

  assert {
    condition = jsondecode(aws_cloudcontrolapi_resource.cis_scan["everywhere"].desired_state) == {
      ScanName      = "shop-dev-scan-everywhere"
      SecurityLevel = "LEVEL_2"
      Schedule      = { Monthly = { StartTime = { TimeOfDay = "23:59", TimeZone = "Europe/Berlin" }, Day = "FRI" } }
      Targets       = { AccountIds = ["ALL_ACCOUNTS"], TargetResourceTags = { Cis = ["always", "yes"], Role = ["web"] } }
    }
    error_message = "Every field must reach AWS, and a scan of the organization must have no tags, because AWS refuses them."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.cis_scan["named"].desired_state).Targets.AccountIds == ["111122223333", "444455556666"] && jsondecode(aws_cloudcontrolapi_resource.cis_scan["named"].desired_state).Schedule.Weekly.Days == ["MON", "WED"] && !can(jsondecode(aws_cloudcontrolapi_resource.cis_scan["named"].desired_state).Tags)
    error_message = "Named accounts and several days must reach AWS."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.cis_scan["daily"].desired_state).Schedule == { Daily = { StartTime = { TimeOfDay = "00:00", TimeZone = "UTC" } } } && jsondecode(aws_cloudcontrolapi_resource.cis_scan["nulls"].desired_state).Schedule.Weekly.Days == ["SUN"] && jsondecode(aws_cloudcontrolapi_resource.cis_scan["nulls"].desired_state).SecurityLevel == "LEVEL_1" && jsondecode(aws_cloudcontrolapi_resource.cis_scan["nulls"].desired_state).Targets.AccountIds == ["SELF"]
    error_message = "A daily scan has no weekday, and null must behave like not set."
  }
}

run "cis_scans_limits" {
  command = plan

  variables {
    cis_scans = { most = { instance_tags = { for index in range(5) : "Tag${index}" => [for value in range(5) : "v${value}"] }, on_weekdays = ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"] } }
  }

  assert {
    condition     = length(jsondecode(aws_cloudcontrolapi_resource.cis_scan["most"].desired_state).Targets.TargetResourceTags) == 5 && length(jsondecode(aws_cloudcontrolapi_resource.cis_scan["most"].desired_state).Schedule.Weekly.Days) == 7
    error_message = "Five tags with five values and all seven days must work."
  }
}

run "cis_scans_key_fails" {
  command = plan

  variables {
    cis_scans = { "A b" = { instance_tags = { Cis = ["yes"] } } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_no_tags_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = {} } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_many_tags_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { for index in range(6) : "Tag${index}" => ["yes"] } } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_tag_key_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { "a!" = ["yes"] } } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_many_values_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = [for value in range(6) : "v${value}"] } } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_no_values_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = [] } } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_empty_value_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = [""] } } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_level_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, level = 3 } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_every_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, every = "once" } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_weekday_name_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, on_weekdays = ["MON"] } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_weekday_empty_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, on_weekdays = [] } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_weekday_with_day_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, every = "day", on_weekdays = ["MONDAY"] } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_two_weekdays_with_month_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, every = "month", on_weekdays = ["MONDAY", "FRIDAY"] } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_time_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, time = "24:00" } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_time_zone_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, time_zone = "" } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_account_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, accounts = ["1"] } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_no_account_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, accounts = [] } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_self_with_others_fails" {
  command = plan

  variables {
    cis_scans = { a = { instance_tags = { Cis = ["yes"] }, accounts = ["SELF", "444455556666"] } }
  }

  expect_failures = [var.cis_scans]
}

run "cis_scans_short_tag_fails" {
  command = plan

  variables {
    tags      = { a = "" }
    cis_scans = { a = { instance_tags = { Cis = ["yes"] } } }
  }

  expect_failures = [var.cis_scans]
}
