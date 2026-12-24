locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  region        = data.aws_region.current.region
  account_id    = data.aws_caller_identity.current.account_id
  partition     = data.aws_partition.current.partition
  catalog       = jsondecode(file("${path.module}/rules.json"))

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  wanted_rules = merge([
    for service, settings in var.resources : {
      for rule, spec in lookup(local.catalog.groups, service, {}) : rule => {
        service     = service
        identifier  = spec.identifier
        description = spec.description
        needs       = tolist(try(spec.needs, []))
        parameters  = merge(tomap(try(spec.parameters, {})), lookup(settings.parameters, rule, {}))
        in_region   = try(contains(local.catalog.region_sets[spec.only_in], local.region), !contains(local.catalog.region_sets[spec.not_in], local.region), true)
      } if !contains(settings.disabled_rules, rule)
    }
  ]...)

  catalog_rules = { for rule, spec in local.wanted_rules : rule => spec if spec.in_region && length(setsubtract(spec.needs, keys(spec.parameters))) == 0 }
  waiting_rules = { for rule, spec in local.wanted_rules : rule => tolist(setsubtract(spec.needs, keys(spec.parameters))) if spec.in_region && length(setsubtract(spec.needs, keys(spec.parameters))) > 0 }
  missing_rules = sort([for rule, spec in local.wanted_rules : rule if !spec.in_region])

  rule_names = merge(
    { for rule in keys(local.catalog_rules) : rule => aws_config_config_rule.catalog[rule].name },
    { for rule in keys(var.rules) : rule => aws_config_config_rule.own[rule].name },
  )

  frequencies = { "1" = "One_Hour", "3" = "Three_Hours", "6" = "Six_Hours", "12" = "Twelve_Hours", "24" = "TwentyFour_Hours" }

  recorder_bucket_arn = "arn:${local.partition}:s3:::${var.bucket_name == null ? "" : var.bucket_name}"
  recorder_folder     = var.bucket_prefix == null ? "" : "${var.bucket_prefix}/"

  alert_patterns = {
    non_compliant   = { "detail-type" = ["Config Rules Compliance Change"], detail = { messageType = ["ComplianceChangeNotification"], newEvaluationResult = { complianceType = ["NON_COMPLIANT"] } } }
    compliant       = { "detail-type" = ["Config Rules Compliance Change"], detail = { messageType = ["ComplianceChangeNotification"], newEvaluationResult = { complianceType = ["COMPLIANT"] }, oldEvaluationResult = { complianceType = ["NON_COMPLIANT"] } } }
    delivery_failed = { "detail-type" = ["Config Configuration Snapshot Delivery Status", "Config Configuration History Delivery Status"], detail = { messageType = [{ suffix = "Failed" }] } }
  }
}
