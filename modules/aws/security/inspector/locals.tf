locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  cis_times = { for label, scan in var.cis_scans : label => { StartTime = { TimeOfDay = scan.time, TimeZone = scan.time_zone } } }
  cis_days  = { for label, scan in var.cis_scans : label => sort([for day in coalesce(scan.on_weekdays, ["SUNDAY"]) : substr(day, 0, 3)]) }

  cis_schedules = {
    for label, scan in var.cis_scans : label => merge(
      { for every in [scan.every] : "Daily" => local.cis_times[label] if every == "day" },
      { for every in [scan.every] : "Weekly" => merge(local.cis_times[label], { Days = local.cis_days[label] }) if every == "week" },
      { for every in [scan.every] : "Monthly" => merge(local.cis_times[label], { Day = local.cis_days[label][0] }) if every == "month" },
    )
  }

  string_fields = [
    "aws_account_id",
    "code_repository_project_name",
    "code_repository_provider_type",
    "code_vulnerability_detector_name",
    "code_vulnerability_detector_tags",
    "code_vulnerability_file_path",
    "component_id",
    "component_type",
    "ec2_instance_image_id",
    "ec2_instance_subnet_id",
    "ec2_instance_vpc_id",
    "ecr_image_architecture",
    "ecr_image_hash",
    "ecr_image_registry",
    "ecr_image_repository_name",
    "ecr_image_tags",
    "exploit_available",
    "finding_arn",
    "finding_status",
    "finding_type",
    "fix_available",
    "lambda_function_execution_role_arn",
    "lambda_function_layers",
    "lambda_function_name",
    "lambda_function_runtime",
    "network_protocol",
    "related_vulnerabilities",
    "resource_id",
    "resource_type",
    "severity",
    "title",
    "vendor_severity",
    "vulnerability_id",
    "vulnerability_source",
  ]

  number_fields = [
    "ecr_image_in_use_count",
    "epss_score",
    "inspector_score",
  ]

  date_fields = [
    "ecr_image_last_in_use_at",
    "ecr_image_pushed_at",
    "first_observed_at",
    "lambda_function_last_modified_at",
    "last_observed_at",
    "updated_at",
  ]
}
