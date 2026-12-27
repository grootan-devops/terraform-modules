module "release_role" {
  source = "../../security/iam/role"
  count  = var.release == null ? 0 : 1

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-lambda-release-${terraform_data.region.output}"
  description              = "Moves the traffic of the function ${local.name} to a new version."
  trusted_services         = ["codedeploy.amazonaws.com"]
  inline_policies          = { release = { json = jsonencode({ Version = "2012-10-17", Statement = local.release_statements }) } }
}

resource "aws_codedeploy_app" "this" {
  count = var.release == null ? 0 : 1

  name             = local.name
  compute_platform = "Lambda"
  tags             = local.tags
}

resource "aws_codedeploy_deployment_config" "this" {
  count = local.gradual ? 1 : 0

  deployment_config_name = "${local.name}-${var.release.type}-${local.release_percent}-${local.release_wait}"
  compute_platform       = "Lambda"

  traffic_routing_config {
    type = var.release.type == "canary" ? "TimeBasedCanary" : "TimeBasedLinear"

    dynamic "time_based_canary" {
      for_each = var.release.type == "canary" ? [local.release_percent] : []

      content {
        percentage = time_based_canary.value
        interval   = local.release_wait
      }
    }

    dynamic "time_based_linear" {
      for_each = var.release.type == "linear" ? [local.release_percent] : []

      content {
        percentage = time_based_linear.value
        interval   = local.release_wait
      }
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_codedeploy_deployment_group" "this" {
  count = var.release == null ? 0 : 1

  app_name               = aws_codedeploy_app.this[0].name
  deployment_group_name  = local.name
  deployment_config_name = local.gradual ? aws_codedeploy_deployment_config.this[0].deployment_config_name : local.all_at_once
  service_role_arn       = module.release_role[0].arn
  tags                   = local.tags

  deployment_style {
    deployment_option = "WITH_TRAFFIC_CONTROL"
    deployment_type   = "BLUE_GREEN"
  }

  auto_rollback_configuration {
    enabled = var.release.auto_rollback
    events  = var.release.auto_rollback ? ["DEPLOYMENT_FAILURE", "DEPLOYMENT_STOP_ON_ALARM", "DEPLOYMENT_STOP_ON_REQUEST"] : []
  }

  dynamic "alarm_configuration" {
    for_each = length(var.release.alarm_names) > 0 ? [var.release.alarm_names] : []

    content {
      enabled = true
      alarms  = alarm_configuration.value
    }
  }

  dynamic "trigger_configuration" {
    for_each = var.release.alerts

    content {
      trigger_name       = trigger_configuration.key
      trigger_target_arn = trigger_configuration.value.sns_topic_arn
      trigger_events     = [for event in trigger_configuration.value.events : local.release_events[event]]
    }
  }

  depends_on = [module.release_role, module.alarms]
}
