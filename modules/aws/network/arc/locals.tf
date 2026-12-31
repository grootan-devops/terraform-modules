locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  partition     = data.aws_partition.current.partition
  account_id    = data.aws_caller_identity.current.account_id
  cluster_arn   = var.routing_control_cluster.create ? aws_route53recoverycontrolconfig_cluster.this[0].arn : var.routing_control_cluster.arn

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  controls = merge([for panel_key, panel in var.control_panels : {
    for name in panel.controls : "${panel_key}/${name}" => { panel = panel_key, name = name }
  }]...)

  safety_rules = merge([for panel_key, panel in var.control_panels : {
    for name, rule in panel.safety_rules : "${panel_key}/${name}" => merge(rule, { panel = panel_key, name = name })
  }]...)

  routing_control_arns = { for key, control in aws_route53recoverycontrolconfig_routing_control.this : key => control.arn }

  zone_events = {
    autoshift           = ["Autoshift In Progress", "Autoshift Completed"]
    practice_run        = ["Practice Run Started", "Practice Run Succeeded", "Practice Run Interrupted", "Practice Run Failed"]
    practice_run_failed = ["Practice Run Interrupted", "Practice Run Failed"]
    manual_shift        = ["Manual Shift Started", "Manual Shift Updated", "Manual Shift Canceled"]
  }

  plan_events = {
    plan_execution = {
      detail_types = ["ARC Region Switch Plan Execution"]
      detail       = { eventType = [{ exists = true }] }
    }
    plan_warning = {
      detail_types = ["ARC Region Switch Plan Evaluation", "ARC Region Switch Plan Execution"]
      detail       = { metadata = { warning = [{ exists = true }] } }
    }
  }

  step_types = {
    approval                  = "ManualApproval"
    aurora_global             = "AuroraGlobalDatabase"
    aurora_instance_scaling   = "AuroraProvisionedScaling"
    aurora_serverless_scaling = "AuroraServerlessScaling"
    auto_scaling              = "EC2AutoScaling"
    documentdb_global         = "DocumentDb"
    ecs                       = "ECSServiceScaling"
    eks                       = "EKSResourceScaling"
    event_sources             = "LambdaEventSourceMapping"
    health_check              = "Route53HealthCheck"
    lambda                    = "CustomActionLambda"
    neptune_global            = "NeptuneGlobalDatabase"
    parallel                  = "Parallel"
    plan                      = "ARCRegionSwitchPlan"
    rds_create_replica        = "RdsCreateCrossRegionReplica"
    rds_promote_replica       = "RdsPromoteReadReplica"
    rds_switchover_replica    = "RdsSwitchoverReadReplica"
    routing_controls          = "ARCRoutingControl"
  }

  plan_names = { for key, plan in var.region_switch_plans : key => coalesce(plan.plan_name, "${local.rendered_name}-${key}") }
  role_arns  = { for key, plan in var.region_switch_plans : key => plan.role == null ? module.role[key].arn : plan.role.arn }

  steps = {
    for key, plan in var.region_switch_plans : key => flatten([
      for workflow in values(plan.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]
    ])
  }

  plans_with_health_checks = toset([for key, steps in local.steps : key if anytrue([for step in steps : step.health_check != null])])
}
