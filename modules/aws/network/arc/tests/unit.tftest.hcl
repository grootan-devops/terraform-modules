variables {
  application = "shop"
  environment = "dev"
  name        = "dr"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_arcregionswitch_route53_health_checks" {
    defaults = {
      health_checks = [{ health_check_id = "check-us", hosted_zone_id = "Z0123456789", record_name = "app.example.com.", region = "us-east-1", status = "healthy" }]
    }
  }

  mock_resource "aws_arcregionswitch_plan" {
    defaults = { arn = "arn:aws:arc-region-switch::111122223333:plan/shop-dev-dr-shop:0123ab" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_route53recoverycontrolconfig_cluster" {
    defaults = {
      arn               = "arn:aws:route53-recovery-control::111122223333:cluster/mocked"
      cluster_endpoints = [{ endpoint = "https://one.example.com", region = "us-east-1" }]
    }
  }

  mock_resource "aws_route53recoverycontrolconfig_routing_control" {
    defaults = { arn = "arn:aws:route53-recovery-control::111122223333:controlpanel/0123456789abcdef0123456789abcdef/routingcontrol/0123456789abcdef" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = length(aws_arcregionswitch_plan.this) + length(module.role) + length(aws_arczonalshift_zonal_autoshift_configuration.this) + length(aws_arczonalshift_autoshift_observer_notification_status.this) + length(aws_route53recoverycontrolconfig_cluster.this) + length(aws_route53recoverycontrolconfig_control_panel.this) + length(aws_route53recoverycontrolconfig_routing_control.this) + length(aws_route53recoverycontrolconfig_safety_rule.this) + length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "Nothing may be created, and nothing paid, by default."
  }

  assert {
    condition     = output.cluster_arn == null && length(output.cluster_endpoints) + length(output.region_switch_plan_arns) + length(output.role_arns) + length(output.health_check_ids) + length(output.routing_control_arns) + length(output.alert_rule_arns) == 0
    error_message = "Every output must be empty by default."
  }
}

run "zonal_autoshift" {
  command   = apply
  state_key = "zonal"

  variables {
    zonal_autoshift = {
      web = { resource_arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/0123456789abcdef", outcome_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], blocking_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:release"], allowed_windows = ["Mon:09:00-Mon:17:00"], blocked_dates = ["2027-01-31"] }
      eks = { resource_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop", outcome_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], blocked_windows = ["Fri:12:00-Mon:06:00"], enabled = false }
    }
    autoshift_notifications = false
  }

  assert {
    condition     = aws_arczonalshift_zonal_autoshift_configuration.this["web"].zonal_autoshift_status == "ENABLED" && aws_arczonalshift_zonal_autoshift_configuration.this["web"].outcome_alarms[0].type == "CLOUDWATCH" && length(aws_arczonalshift_zonal_autoshift_configuration.this["web"].blocking_alarms) == 1 && aws_arczonalshift_zonal_autoshift_configuration.this["web"].blocked_windows == null
    error_message = "Every field must reach AWS, and empty lists must not."
  }

  assert {
    condition     = aws_arczonalshift_zonal_autoshift_configuration.this["eks"].zonal_autoshift_status == "DISABLED" && aws_arczonalshift_zonal_autoshift_configuration.this["eks"].blocked_windows == tolist(["Fri:12:00-Mon:06:00"]) && aws_arczonalshift_autoshift_observer_notification_status.this[0].status == "DISABLED"
    error_message = "Off must be sent to AWS."
  }
}

run "zonal_autoshift_off" {
  command   = apply
  state_key = "zonal"

  assert {
    condition     = length(aws_arczonalshift_zonal_autoshift_configuration.this) + length(aws_arczonalshift_autoshift_observer_notification_status.this) == 0
    error_message = "Everything must go again."
  }
}

run "routing_controls" {
  command = apply

  variables {
    routing_control_cluster = { create = true, network_type = "DUALSTACK" }
    control_panels = {
      app = {
        controls = ["eu", "us", "maintenance"]
        safety_rules = {
          one-on = { threshold = 1, asserted_controls = ["eu", "us"] }
          gate   = { type = "OR", inverted = true, wait_period_ms = 1000, gating_controls = ["maintenance"], target_controls = ["eu", "us"] }
        }
      }
    }
  }

  assert {
    condition     = aws_route53recoverycontrolconfig_cluster.this[0].network_type == "DUALSTACK" && aws_route53recoverycontrolconfig_control_panel.this["app"].name == "shop-dev-dr-app" && aws_route53recoverycontrolconfig_routing_control.this["app/eu"].name == "shop-dev-dr-app-eu"
    error_message = "Cluster, panel and controls must have their names."
  }

  assert {
    condition     = length(aws_route53recoverycontrolconfig_safety_rule.this["app/one-on"].asserted_controls) == 2 && aws_route53recoverycontrolconfig_safety_rule.this["app/one-on"].rule_config[0].threshold == 1 && aws_route53recoverycontrolconfig_safety_rule.this["app/one-on"].wait_period_ms == 5000 && aws_route53recoverycontrolconfig_safety_rule.this["app/one-on"].gating_controls == null
    error_message = "An assertion rule must hold its controls."
  }

  assert {
    condition     = length(aws_route53recoverycontrolconfig_safety_rule.this["app/gate"].target_controls) == 2 && aws_route53recoverycontrolconfig_safety_rule.this["app/gate"].rule_config[0].inverted && aws_route53recoverycontrolconfig_safety_rule.this["app/gate"].rule_config[0].type == "OR"
    error_message = "A gating rule must hold its gates and targets."
  }

  assert {
    condition     = output.cluster_endpoints["us-east-1"] == "https://one.example.com" && length(output.routing_control_arns) == 3
    error_message = "Endpoints and controls must be outputs."
  }
}

run "routing_controls_in_shared_cluster" {
  command = apply

  variables {
    routing_control_cluster = { arn = "arn:aws:route53-recovery-control::111122223333:cluster/shared" }
    control_panels          = { app = { controls = ["eu"] } }
  }

  assert {
    condition     = length(aws_route53recoverycontrolconfig_cluster.this) == 0 && aws_route53recoverycontrolconfig_control_panel.this["app"].cluster_arn == "arn:aws:route53-recovery-control::111122223333:cluster/shared"
    error_message = "No second cluster may be paid."
  }
}

run "region_switch_every_step" {
  command   = apply
  state_key = "plan"

  variables {
    routing_control_cluster = { arn = "arn:aws:route53-recovery-control::111122223333:cluster/shared" }
    control_panels          = { app = { controls = ["eu", "us"] } }
    region_switch_plans = {
      shop = {
        regions               = ["eu-west-1", "us-east-1"]
        primary_region        = "eu-west-1"
        description           = "Move the shop"
        recovery_time_minutes = 60
        quota_checks          = "request"
        alarms = {
          health = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:health" }
          down   = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:down", type = "trigger" }
          other  = { arn = "arn:aws:cloudwatch:us-east-1:444455556666:alarm:down", type = "trigger", cross_account_role = "arn:aws:iam::444455556666:role/recovery", external_id = "shop" }
        }
        triggers = { outage = { action = "activate", target_region = "us-east-1", conditions = { down = "red", other = "green" } } }
        report   = { bucket_name = "shop-reports", prefix = "recovery", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
        workflows = {
          failover = {
            action = "activate"
            steps = [
              { name = "approval", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } },
              { name = "plan", plan = { arn = "arn:aws:arc-region-switch::111122223333:plan/child:0123ab" } },
              { name = "lambda", lambda = { skip_unplanned = true, functions = [{ arn = "arn:aws:lambda:eu-west-1:111122223333:function:switch", payload = "{}" }, { arn = "arn:aws:lambda:us-east-1:444455556666:function:switch", cross_account_role = "arn:aws:iam::444455556666:role/recovery", external_id = "shop" }] } },
              { name = "event-sources", event_sources = { action = "enable", skip_unplanned = true, mappings = { us-east-1 = { arn = "arn:aws:lambda:us-east-1:111122223333:event-source-mapping:0123", function_arn = "arn:aws:lambda:us-east-1:111122223333:function:worker" } } } },
              { name = "auto-scaling", auto_scaling = { wait_for_healthy_targets = true, minimum_percent_unplanned = 50, groups = [{ arn = "arn:aws:autoscaling:eu-west-1:111122223333:autoScalingGroup:0123:autoScalingGroupName/a" }, { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0123:autoScalingGroupName/a" }] } },
              { name = "ecs", ecs = { wait_for_healthy_targets = true, minimum_percent_unplanned = 50, services = [{ cluster_arn = "arn:aws:ecs:eu-west-1:111122223333:cluster/shop", service_arn = "arn:aws:ecs:eu-west-1:111122223333:service/shop/web" }, { cluster_arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", service_arn = "arn:aws:ecs:us-east-1:111122223333:service/shop/web" }] } },
              { name = "eks", eks = { minimum_percent_unplanned = 50, clusters = [{ arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop" }, { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop" }], workloads = [{ namespace = "web", regions = { eu-west-1 = { name = "web" }, us-east-1 = { name = "web", hpa_name = "web" } } }] } },
              { name = "aurora", aurora_global = { global_cluster_id = "shop", failover_unplanned = true, cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:shop", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:shop" } } },
              { name = "documentdb", documentdb_global = { global_cluster_id = "docs", failover_unplanned = true, cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:docs", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:docs" } } },
              { name = "neptune", neptune_global = { global_cluster_id = "graph", failover_unplanned = true, cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:graph", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:graph" } } },
              { name = "aurora-instances", aurora_instance_scaling = { global_cluster_id = "shop", cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:shop", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:shop" }, instance_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:db:shop-1", us-east-1 = "arn:aws:rds:us-east-1:111122223333:db:shop-1" } } },
              { name = "aurora-serverless", aurora_serverless_scaling = { global_cluster_id = "shop", cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:shop", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:shop" } } },
              { name = "rds-promote", rds_promote_replica = { instance_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:db:orders", us-east-1 = "arn:aws:rds:us-east-1:111122223333:db:orders" } } },
              { name = "rds-switchover", rds_switchover_replica = { promote_unplanned = true, instance_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:db:oracle", us-east-1 = "arn:aws:rds:us-east-1:111122223333:db:oracle" } } },
              { name = "routing-controls", routing_controls = { regions = { us-east-1 = { "app/us" = "On", "app/eu" = "Off" } } } },
              { name = "dns", timeout_minutes = 10, description = "Move visitors", health_check = { zone_id = "Z0123456789", record_name = "app.example.com", record_sets = { us-east-1 = "spare" } } },
              { name = "together", parallel = [
                { name = "approval", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } },
                { name = "plan", plan = { arn = "arn:aws:arc-region-switch::111122223333:plan/child:0123ab" } },
                { name = "lambda", lambda = { skip_unplanned = true, functions = [{ arn = "arn:aws:lambda:eu-west-1:111122223333:function:switch", payload = "{}" }, { arn = "arn:aws:lambda:us-east-1:444455556666:function:switch", cross_account_role = "arn:aws:iam::444455556666:role/recovery", external_id = "shop" }] } },
                { name = "event-sources", event_sources = { action = "enable", skip_unplanned = true, mappings = { us-east-1 = { arn = "arn:aws:lambda:us-east-1:111122223333:event-source-mapping:0123", function_arn = "arn:aws:lambda:us-east-1:111122223333:function:worker" } } } },
                { name = "auto-scaling", auto_scaling = { wait_for_healthy_targets = true, minimum_percent_unplanned = 50, groups = [{ arn = "arn:aws:autoscaling:eu-west-1:111122223333:autoScalingGroup:0123:autoScalingGroupName/a" }, { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0123:autoScalingGroupName/a" }] } },
                { name = "ecs", ecs = { wait_for_healthy_targets = true, minimum_percent_unplanned = 50, services = [{ cluster_arn = "arn:aws:ecs:eu-west-1:111122223333:cluster/shop", service_arn = "arn:aws:ecs:eu-west-1:111122223333:service/shop/web" }, { cluster_arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", service_arn = "arn:aws:ecs:us-east-1:111122223333:service/shop/web" }] } },
                { name = "eks", eks = { minimum_percent_unplanned = 50, clusters = [{ arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop" }, { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop" }], workloads = [{ namespace = "web", regions = { eu-west-1 = { name = "web" }, us-east-1 = { name = "web", hpa_name = "web" } } }] } },
                { name = "aurora", aurora_global = { global_cluster_id = "shop", failover_unplanned = true, cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:shop", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:shop" } } },
                { name = "documentdb", documentdb_global = { global_cluster_id = "docs", failover_unplanned = true, cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:docs", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:docs" } } },
                { name = "neptune", neptune_global = { global_cluster_id = "graph", failover_unplanned = true, cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:graph", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:graph" } } },
                { name = "aurora-instances", aurora_instance_scaling = { global_cluster_id = "shop", cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:shop", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:shop" }, instance_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:db:shop-1", us-east-1 = "arn:aws:rds:us-east-1:111122223333:db:shop-1" } } },
                { name = "aurora-serverless", aurora_serverless_scaling = { global_cluster_id = "shop", cluster_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:cluster:shop", us-east-1 = "arn:aws:rds:us-east-1:111122223333:cluster:shop" } } },
                { name = "rds-promote", rds_promote_replica = { instance_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:db:orders", us-east-1 = "arn:aws:rds:us-east-1:111122223333:db:orders" } } },
                { name = "rds-switchover", rds_switchover_replica = { promote_unplanned = true, instance_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:db:oracle", us-east-1 = "arn:aws:rds:us-east-1:111122223333:db:oracle" } } },
                { name = "routing-controls", routing_controls = { regions = { us-east-1 = { "app/us" = "On", "app/eu" = "Off" } } } },
                { name = "dns", timeout_minutes = 10, description = "Move visitors", health_check = { zone_id = "Z0123456789", record_name = "app.example.com", record_sets = { us-east-1 = "spare" } } },
              ] },
            ]
          }
          rebuild = {
            action = "postRecovery"
            steps  = [{ name = "replica", rds_create_replica = { instance_arns = { eu-west-1 = "arn:aws:rds:eu-west-1:111122223333:db:orders", us-east-1 = "arn:aws:rds:us-east-1:111122223333:db:orders" } } }]
          }
        }
      }
    }
  }

  assert {
    condition     = [for step in one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step : step.execution_block_type] == ["ManualApproval", "ARCRegionSwitchPlan", "CustomActionLambda", "LambdaEventSourceMapping", "EC2AutoScaling", "ECSServiceScaling", "EKSResourceScaling", "AuroraGlobalDatabase", "DocumentDb", "NeptuneGlobalDatabase", "AuroraProvisionedScaling", "AuroraServerlessScaling", "RdsPromoteReadReplica", "RdsSwitchoverReadReplica", "ARCRoutingControl", "Route53HealthCheck", "Parallel"]
    error_message = "Each kind of step must have its type, in order."
  }

  assert {
    condition     = [for step in one(one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step[16].parallel_config).step : step.execution_block_type] == ["ManualApproval", "ARCRegionSwitchPlan", "CustomActionLambda", "LambdaEventSourceMapping", "EC2AutoScaling", "ECSServiceScaling", "EKSResourceScaling", "AuroraGlobalDatabase", "DocumentDb", "NeptuneGlobalDatabase", "AuroraProvisionedScaling", "AuroraServerlessScaling", "RdsPromoteReadReplica", "RdsSwitchoverReadReplica", "ARCRoutingControl", "Route53HealthCheck"]
    error_message = "Each kind must also work inside parallel."
  }

  assert {
    condition     = aws_arcregionswitch_plan.this["shop"].name == "shop-dev-dr-shop" && aws_arcregionswitch_plan.this["shop"].recovery_time_objective_minutes == 60 && aws_arcregionswitch_plan.this["shop"].service_quota_checks_enabled && aws_arcregionswitch_plan.this["shop"].primary_region == "eu-west-1"
    error_message = "The plan must have its settings."
  }

  assert {
    condition     = one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step[2].custom_action_lambda_config[0].lambda[1].external_id == "shop" && one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step[2].custom_action_lambda_config[0].ungraceful[0].behavior == "skip" && one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step[5].ecs_capacity_increase_config[0].wait_elb_target_group_healthy == "enabled" && one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step[7].global_aurora_config[0].ungraceful[0].ungraceful == "failover" && one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step[13].rds_switchover_read_replica_config[0].ungraceful[0].ungraceful == "promoteReadReplica"
    error_message = "Unplanned runs, other accounts and target checks must reach AWS."
  }

  assert {
    condition     = one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step[15].route53_health_check_config[0].timeout_minutes == 10 && one(one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step[15].route53_health_check_config[0].record_set).record_set_identifier == "spare" && length(one([for workflow in aws_arcregionswitch_plan.this["shop"].workflow : workflow if workflow.workflow_target_action == "activate"]).step[6].eks_resource_scaling_config[0].scaling_resources[0].resources) == 2
    error_message = "Health check and EKS steps must have their fields."
  }

  assert {
    condition     = one(aws_arcregionswitch_plan.this["shop"].report_configuration[0].report_output[0].s3_configuration).bucket_path == "s3://shop-reports/recovery" && one(aws_arcregionswitch_plan.this["shop"].report_configuration[0].report_output[0].s3_configuration).bucket_owner == "111122223333" && length(aws_arcregionswitch_plan.this["shop"].associated_alarms) == 3 && length(aws_arcregionswitch_plan.this["shop"].triggers[0].conditions) == 2
    error_message = "Report, alarms and triggers must reach AWS."
  }

  assert {
    condition     = jsonencode(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "RunFunctions"]).Resource) == jsonencode(["arn:aws:lambda:eu-west-1:111122223333:function:switch"]) && jsonencode(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "UseOtherAccounts"]).Resource) == jsonencode(["arn:aws:iam::444455556666:role/recovery"])
    error_message = "The role may use only the named functions, and other accounts only through their role."
  }

  assert {
    condition     = length(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "ReadAlarms"]).Resource) == 2 && jsonencode(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "WriteReports"]).Resource) == jsonencode(["arn:aws:s3:::shop-reports/recovery/*"]) && jsonencode(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "EncryptReports"]).Resource) == jsonencode(["arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"]) && jsonencode(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "StartByTrigger"]).Resource) == jsonencode(["arn:aws:arc-region-switch::111122223333:plan/shop-dev-dr-shop:*"])
    error_message = "Alarms, reports and triggers need their rights."
  }

  assert {
    condition     = contains(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "FailOverDatabases"]).Resource, "arn:aws:rds::111122223333:global-cluster:graph") && jsonencode(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "ReadRecords"]).Resource) == jsonencode(["arn:aws:route53:::hostedzone/Z0123456789"]) && contains(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "SwitchReplicas"]).Action, "rds:PromoteReadReplica") && contains(one([for statement in local.role_statements["shop"] : statement if statement.Sid == "ReadTasks"]).Resource, "arn:aws:ecs:us-east-1:111122223333:task/shop/*")
    error_message = "Databases, records and tasks must be named one by one."
  }

  assert {
    condition     = output.health_check_ids["shop"]["app.example.com/us-east-1"] == "check-us" && output.role_arns["shop"] == "arn:aws:iam::111122223333:role/mocked"
    error_message = "Health checks and role must be outputs."
  }
}

run "region_switch_off" {
  command   = apply
  state_key = "plan"

  assert {
    condition     = length(aws_arcregionswitch_plan.this) + length(module.role) == 0
    error_message = "The plan and its role must go again."
  }
}

run "region_switch_small_with_own_role" {
  command = apply

  variables {
    region_switch_plans = {
      shop = {
        regions           = ["eu-west-1", "us-east-1"]
        recovery_approach = "activeActive"
        plan_name         = "shop"
        role              = { arn = "arn:aws:iam::111122223333:role/own" }
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
          away = { action = "deactivate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  assert {
    condition     = length(module.role) == 0 && aws_arcregionswitch_plan.this["shop"].execution_role == "arn:aws:iam::111122223333:role/own" && aws_arcregionswitch_plan.this["shop"].name == "shop" && !aws_arcregionswitch_plan.this["shop"].service_quota_checks_enabled && length(data.aws_arcregionswitch_route53_health_checks.this) == 0
    error_message = "An own role and name must be used, and quota checks stay off."
  }
}

run "region_switch_least_rights" {
  command = apply

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  assert {
    condition     = [for statement in local.role_statements["shop"] : statement.Sid] == ["ReadOwnPlan", "CheckOwnRights"]
    error_message = "A plan with only an approval needs no other rights."
  }
}

run "alerts" {
  command = apply

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
    alerts = {
      zones = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
      all   = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", enabled = false, events = ["autoshift", "practice_run", "practice_run_failed", "manual_shift", "plan_execution", "plan_warning"] }
    }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["zones"].event_pattern)["$or"][0]["detail-type"] == ["Autoshift In Progress", "Autoshift Completed", "Practice Run Interrupted", "Practice Run Failed"] && length(jsondecode(aws_cloudwatch_event_rule.alert["zones"].event_pattern)["$or"]) == 1 && aws_cloudwatch_event_rule.alert["zones"].state == "ENABLED"
    error_message = "The default covers autoshifts and failed tests."
  }

  assert {
    condition     = length(jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern)["$or"]) == 3 && jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern)["$or"][1].resources == ["arn:aws:arc-region-switch::111122223333:plan/shop-dev-dr-shop:0123ab"] && aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && aws_cloudwatch_event_target.alert["all"].arn == "arn:aws:sns:us-east-1:111122223333:alerts"
    error_message = "Plan events cover only the plans of this call."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "plan_name_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        plan_name      = "a name that is much too long for a plan"
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_regions_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1"]
        primary_region = "eu-west-1"

        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_primary_region_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions = ["eu-west-1", "us-east-1"]

        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_recovery_time_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions               = ["eu-west-1", "us-east-1"]
        primary_region        = "eu-west-1"
        recovery_time_minutes = 0
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_role_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        role           = { arn = "x" }
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_alarm_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        alarms         = { a = { arn = "x" } }
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_trigger_region_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        alarms         = { a = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a", type = "trigger" } }
        triggers       = { t = { action = "activate", target_region = "eu-north-1", conditions = { a = "red" } } }
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_trigger_alarm_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        triggers       = { t = { action = "activate", target_region = "us-east-1", conditions = { a = "red" } } }
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_report_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        report         = { bucket_name = "my.bucket" }
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_workflow_action_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"

        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
          x    = { action = "stop", steps = [{ name = "x", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_without_activate_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"

        workflows = {
          both = { action = "postRecovery", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_active_active_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions           = ["eu-west-1", "us-east-1"]
        recovery_approach = "activeActive"
        workflows = {
          both = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "plan_workflow_twice_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"

        workflows = {
          both  = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
          again = { action = "activate", steps = [{ name = "ask", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_two_kinds_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" }, plan = { arn = "x" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_parallel_empty_kind_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", parallel = [{ name = "y" }] }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_too_many_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"

        workflows = {
          go = { action = "activate", steps = [for index in range(101) : { name = "x", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_timeout_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", approval = { role_arn = "arn:aws:iam::111122223333:role/on-call" }, timeout_minutes = 0 }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_approval_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", approval = { role_arn = "x" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_lambda_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", lambda = { functions = [{ arn = "x" }] } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_event_sources_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", event_sources = { action = "stop", mappings = {} } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_auto_scaling_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", auto_scaling = { groups = [{ arn = "x" }] } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_ecs_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", ecs = { services = [] } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_eks_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", eks = { clusters = [], workloads = [] } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_database_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", aurora_global = { global_cluster_id = "x", cluster_arns = {} } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_routing_state_fails" {
  command = plan

  variables {
    routing_control_cluster = { arn = "arn:aws:route53-recovery-control::111122223333:cluster/shared" }
    control_panels          = { app = { controls = ["eu", "us"] } }
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", routing_controls = { regions = { us-east-1 = { "app/us" = "Up" } } } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_routing_unknown_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", routing_controls = { regions = { us-east-1 = { "app/us" = "On" } } } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "step_health_check_fails" {
  command = plan

  variables {
    region_switch_plans = {
      shop = {
        regions        = ["eu-west-1", "us-east-1"]
        primary_region = "eu-west-1"
        workflows = {
          go = { action = "activate", steps = [{ name = "x", health_check = { zone_id = "x", record_name = "a.example.com" } }] }
        }
      }
    }
  }

  expect_failures = [var.region_switch_plans]
}

run "managed_policy_arns_fails" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "permissions_boundary_arn_fails" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "zonal_resource_fails" {
  command = plan

  variables {
    zonal_autoshift = { a = { resource_arn = "x", outcome_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a"] } }
  }

  expect_failures = [var.zonal_autoshift]
}

run "zonal_no_alarm_fails" {
  command = plan

  variables {
    zonal_autoshift = { a = { resource_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop", outcome_alarm_arns = [] } }
  }

  expect_failures = [var.zonal_autoshift]
}

run "zonal_two_windows_fails" {
  command = plan

  variables {
    zonal_autoshift = { a = { resource_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop", outcome_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a"], allowed_windows = ["Mon:09:00-Mon:17:00"], blocked_windows = ["Tue:09:00-Tue:17:00"] } }
  }

  expect_failures = [var.zonal_autoshift]
}

run "zonal_window_fails" {
  command = plan

  variables {
    zonal_autoshift = { a = { resource_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop", outcome_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a"], allowed_windows = ["Monday"] } }
  }

  expect_failures = [var.zonal_autoshift]
}

run "zonal_date_fails" {
  command = plan

  variables {
    zonal_autoshift = { a = { resource_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop", outcome_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a"], blocked_dates = ["2027-02-31"] } }
  }

  expect_failures = [var.zonal_autoshift]
}

run "cluster_two_fails" {
  command = plan

  variables {
    routing_control_cluster = { create = true, arn = "arn:aws:route53-recovery-control::111122223333:cluster/shared" }
  }

  expect_failures = [var.routing_control_cluster]
}

run "cluster_arn_fails" {
  command = plan

  variables {
    routing_control_cluster = { arn = "x" }
  }

  expect_failures = [var.routing_control_cluster]
}

run "cluster_network_fails" {
  command = plan

  variables {
    routing_control_cluster = { network_type = "IPV6" }
  }

  expect_failures = [var.routing_control_cluster]
}

run "panel_without_cluster_fails" {
  command = plan

  variables {
    control_panels = { app = { controls = ["eu"] } }
  }

  expect_failures = [var.control_panels]
}

run "panel_control_name_fails" {
  command = plan

  variables {
    routing_control_cluster = { arn = "arn:aws:route53-recovery-control::111122223333:cluster/shared" }
    control_panels          = { app = { controls = ["EU"] } }
  }

  expect_failures = [var.control_panels]
}

run "panel_empty_fails" {
  command = plan

  variables {
    routing_control_cluster = { arn = "arn:aws:route53-recovery-control::111122223333:cluster/shared" }
    control_panels          = { app = { controls = [] } }
  }

  expect_failures = [var.control_panels]
}

run "rule_without_controls_fails" {
  command = plan

  variables {
    routing_control_cluster = { arn = "arn:aws:route53-recovery-control::111122223333:cluster/shared" }
    control_panels          = { app = { controls = ["eu"], safety_rules = { r = { threshold = 1 } } } }
  }

  expect_failures = [var.control_panels]
}

run "rule_unknown_control_fails" {
  command = plan

  variables {
    routing_control_cluster = { arn = "arn:aws:route53-recovery-control::111122223333:cluster/shared" }
    control_panels          = { app = { controls = ["eu"], safety_rules = { r = { threshold = 1, asserted_controls = ["us"] } } } }
  }

  expect_failures = [var.control_panels]
}

run "rule_threshold_fails" {
  command = plan

  variables {
    routing_control_cluster = { arn = "arn:aws:route53-recovery-control::111122223333:cluster/shared" }
    control_panels          = { app = { controls = ["eu"], safety_rules = { r = { threshold = 2, asserted_controls = ["eu"] } } } }
  }

  expect_failures = [var.control_panels]
}

run "alert_key_fails" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alert_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "alert_without_plan_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["plan_warning"] } }
  }

  expect_failures = [var.alerts]
}
