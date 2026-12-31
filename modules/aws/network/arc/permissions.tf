locals {
  step_resources = {
    for key, steps in local.steps : key => {
      plans         = [for step in steps : step.plan if step.plan != null]
      functions     = flatten([for step in steps : step.lambda.functions if step.lambda != null])
      event_sources = flatten([for step in steps : values(step.event_sources.mappings) if step.event_sources != null])
      groups        = flatten([for step in steps : step.auto_scaling.groups if step.auto_scaling != null])
      services      = flatten([for step in steps : step.ecs.services if step.ecs != null])
      clusters      = flatten([for step in steps : step.eks.clusters if step.eks != null])
      controls      = [for step in steps : step.routing_controls if step.routing_controls != null]
      health_checks = [for step in steps : step.health_check if step.health_check != null]
      promotions    = [for step in steps : step.rds_promote_replica if step.rds_promote_replica != null]
      new_replicas  = [for step in steps : step.rds_create_replica if step.rds_create_replica != null]
      switchovers   = [for step in steps : step.rds_switchover_replica if step.rds_switchover_replica != null]
      instances     = [for step in steps : step.aurora_instance_scaling if step.aurora_instance_scaling != null]
      serverless    = [for step in steps : step.aurora_serverless_scaling if step.aurora_serverless_scaling != null]
      databases = concat(
        [for step in steps : step.aurora_global if step.aurora_global != null],
        [for step in steps : step.documentdb_global if step.documentdb_global != null],
        [for step in steps : step.neptune_global if step.neptune_global != null],
      )
    }
  }

  own_resources = {
    for key, kinds in local.step_resources : key => {
      for kind, resources in kinds : kind => [for resource in resources : resource if resource.cross_account_role == null]
    }
  }

  cross_account_roles = {
    for key, kinds in local.step_resources : key => distinct(compact(concat(
      flatten([for resources in values(kinds) : [for resource in resources : resource.cross_account_role]]),
      [for alarm in values(var.region_switch_plans[key].alarms) : alarm.cross_account_role],
    )))
  }

  waits_for_targets = {
    for key, steps in local.steps : key => {
      auto_scaling = anytrue([for step in steps : try(step.auto_scaling.wait_for_healthy_targets, false)])
      ecs          = anytrue([for step in steps : try(step.ecs.wait_for_healthy_targets, false)])
    }
  }

  statements = {
    for key, own in local.own_resources : key => [
      {
        sid       = "ReadOwnPlan"
        actions   = ["arc-region-switch:GetPlan", "arc-region-switch:GetPlanExecution", "arc-region-switch:ListPlanExecutions"]
        resources = ["arn:${local.partition}:arc-region-switch::${local.account_id}:plan/${local.plan_names[key]}:*"]
      },
      {
        sid       = "CheckOwnRights"
        actions   = ["iam:SimulatePrincipalPolicy"]
        resources = ["arn:${local.partition}:iam::${local.account_id}:role/${substr("${local.rendered_name}-arc-${key}", 0, 58)}*"]
      },
      {
        sid       = "UseOtherAccounts"
        actions   = ["sts:AssumeRole"]
        resources = local.cross_account_roles[key]
      },
      {
        sid       = "ReadAlarms"
        actions   = ["cloudwatch:DescribeAlarms", "cloudwatch:DescribeAlarmHistory"]
        resources = distinct([for alarm in values(var.region_switch_plans[key].alarms) : "arn:${local.partition}:cloudwatch:${split(":", alarm.arn)[3]}:${local.account_id}:alarm:*" if alarm.cross_account_role == null])
      },
      {
        sid       = "StartByTrigger"
        actions   = ["arc-region-switch:StartPlanExecution"]
        resources = length(var.region_switch_plans[key].triggers) == 0 ? [] : ["arn:${local.partition}:arc-region-switch::${local.account_id}:plan/${local.plan_names[key]}:*"]
      },
      {
        sid       = "WriteReports"
        actions   = ["s3:PutObject"]
        resources = [for report in var.region_switch_plans[key].report[*] : "arn:${local.partition}:s3:::${report.bucket_name}/${report.prefix == null ? "" : "${report.prefix}/"}*"]
      },
      {
        sid       = "EncryptReports"
        actions   = ["kms:Encrypt", "kms:GenerateDataKey"]
        resources = compact([for report in var.region_switch_plans[key].report[*] : report.kms_key_arn])
      },
      {
        sid       = "ReadQuotas"
        actions   = ["servicequotas:GetServiceQuota"]
        resources = var.region_switch_plans[key].quota_checks == "off" ? [] : ["*"]
      },
      {
        sid       = "RequestQuotas"
        actions   = ["servicequotas:GetRequestedServiceQuotaChange", "servicequotas:RequestServiceQuotaIncrease"]
        resources = var.region_switch_plans[key].quota_checks == "request" ? ["*"] : []
      },
      {
        sid       = "RunChildPlans"
        actions   = ["arc-region-switch:CancelPlanExecution", "arc-region-switch:GetPlanExecution", "arc-region-switch:ListPlanExecutionEvents", "arc-region-switch:ListPlanExecutions", "arc-region-switch:StartPlanExecution", "arc-region-switch:UpdatePlanExecution"]
        resources = distinct([for plan in own.plans : plan.arn])
      },
      {
        sid       = "RunFunctions"
        actions   = ["lambda:GetFunction", "lambda:InvokeFunction"]
        resources = distinct([for function in own.functions : function.arn])
      },
      {
        sid       = "SwitchEventSources"
        actions   = ["lambda:GetEventSourceMapping", "lambda:UpdateEventSourceMapping"]
        resources = distinct([for mapping in own.event_sources : mapping.arn])
      },
      {
        sid       = "ReadEventSourceFunctions"
        actions   = ["lambda:GetFunction"]
        resources = distinct([for mapping in own.event_sources : mapping.function_arn])
      },
      {
        sid       = "ScaleGroups"
        actions   = ["autoscaling:UpdateAutoScalingGroup"]
        resources = distinct([for group in own.groups : group.arn])
      },
      {
        sid       = "ReadGroups"
        actions   = concat(["autoscaling:DescribeAutoScalingGroups"], var.region_switch_plans[key].quota_checks == "off" ? [] : ["autoscaling:DescribeLaunchConfigurations", "ec2:DescribeInstances", "ec2:DescribeLaunchTemplateVersions"])
        resources = length(own.groups) == 0 ? [] : ["*"]
      },
      {
        sid       = "ReadCapacityMetrics"
        actions   = ["cloudwatch:GetMetricStatistics"]
        resources = length(own.groups) + length(own.services) == 0 ? [] : ["*"]
      },
      {
        sid       = "ReadTargets"
        actions   = ["elasticloadbalancing:DescribeTargetHealth"]
        resources = length(own.groups) > 0 && local.waits_for_targets[key].auto_scaling || length(own.services) > 0 && local.waits_for_targets[key].ecs ? ["*"] : []
      },
      {
        sid       = "ScaleServices"
        actions   = ["ecs:DescribeServices", "ecs:UpdateService"]
        resources = distinct([for service in own.services : service.service_arn])
      },
      {
        sid       = "ReadEcsClusters"
        actions   = ["ecs:DescribeClusters"]
        resources = distinct([for service in own.services : service.cluster_arn])
      },
      {
        sid       = "ScaleServiceTargets"
        actions   = concat(["application-autoscaling:DescribeScalableTargets", "application-autoscaling:RegisterScalableTarget", "ecs:ListServices"], var.region_switch_plans[key].quota_checks == "off" ? [] : ["ecs:DescribeCapacityProviders", "ecs:DescribeTaskDefinition"])
        resources = length(own.services) == 0 ? [] : ["*"]
      },
      {
        sid       = "ListTasks"
        actions   = ["ecs:ListTasks"]
        resources = length(own.services) > 0 && local.waits_for_targets[key].ecs ? ["*"] : []
      },
      {
        sid       = "ReadTasks"
        actions   = ["ecs:DescribeContainerInstances", "ecs:DescribeTasks"]
        resources = local.waits_for_targets[key].ecs ? distinct(flatten([for service in own.services : [for type in ["container-instance", "task"] : "${replace(service.cluster_arn, ":cluster/", ":${type}/")}/*"]])) : []
      },
      {
        sid       = "ReadEksClusters"
        actions   = concat(["eks:DescribeCluster"], var.region_switch_plans[key].quota_checks == "off" ? [] : ["eks:ListFargateProfiles", "eks:ListNodegroups"])
        resources = distinct([for cluster in own.clusters : cluster.arn])
      },
      {
        sid       = "ReadNodeGroups"
        actions   = ["eks:DescribeNodegroup"]
        resources = var.region_switch_plans[key].quota_checks == "off" ? [] : distinct([for cluster in own.clusters : "${replace(cluster.arn, ":cluster/", ":nodegroup/")}/*"])
      },
      {
        sid       = "ReadEksAccess"
        actions   = ["eks:ListAssociatedAccessPolicies"]
        resources = distinct([for cluster in own.clusters : "${replace(cluster.arn, ":cluster/", ":access-entry/")}/*"])
      },
      {
        sid       = "ReadDatabases"
        actions   = ["rds:DescribeDBClusters", "rds:DescribeGlobalClusters"]
        resources = length(own.databases) == 0 ? [] : ["*"]
      },
      {
        sid       = "FailOverDatabases"
        actions   = ["rds:FailoverGlobalCluster", "rds:SwitchoverGlobalCluster"]
        resources = distinct(flatten([for database in own.databases : concat(["arn:${local.partition}:rds::${local.account_id}:global-cluster:${database.global_cluster_id}"], values(database.cluster_arns))]))
      },
      {
        sid       = "ScaleAuroraInstances"
        actions   = ["rds:CreateDBInstance", "rds:DescribeDBClusters", "rds:DescribeDBInstances", "rds:DescribeGlobalClusters", "rds:ModifyDBInstance"]
        resources = distinct(flatten([for database in own.instances : concat(["arn:${local.partition}:rds::${local.account_id}:global-cluster:${database.global_cluster_id}"], values(database.cluster_arns), values(database.instance_arns))]))
      },
      {
        sid       = "ReadInstanceTypes"
        actions   = concat(["ec2:DescribeInstanceTypes"], length(own.instances) > 0 ? ["rds:DescribeOrderableDBInstanceOptions"] : [], length(own.serverless) > 0 ? ["cloudwatch:GetMetricData"] : [])
        resources = length(own.instances) + length(own.serverless) == 0 ? [] : ["*"]
      },
      {
        sid     = "ScaleAuroraServerless"
        actions = ["rds:DescribeDBClusters", "rds:DescribeDBInstances", "rds:DescribeGlobalClusters", "rds:ModifyDBCluster", "rds:RebootDBInstance"]
        resources = distinct(flatten([for database in own.serverless : concat(
          ["arn:${local.partition}:rds::${local.account_id}:global-cluster:${database.global_cluster_id}"],
          values(database.cluster_arns),
          [for region in keys(database.cluster_arns) : "arn:${local.partition}:rds:${region}:${local.account_id}:db:*"],
        )]))
      },
      {
        sid       = "PromoteReplicas"
        actions   = ["rds:DescribeDBInstances", "rds:ModifyDBInstance", "rds:PromoteReadReplica"]
        resources = distinct(flatten([for database in own.promotions : values(database.instance_arns)]))
      },
      {
        sid       = "CreateReplicas"
        actions   = ["rds:CreateDBInstanceReadReplica", "rds:DescribeDBInstances", "rds:ModifyDBInstance", "rds:PromoteReadReplica"]
        resources = length(own.new_replicas) == 0 ? [] : ["*"]
      },
      {
        sid       = "SwitchReplicas"
        actions   = concat(["rds:DescribeDBInstances", "rds:DescribePendingMaintenanceActions", "rds:ModifyDBInstance", "rds:SwitchoverReadReplica"], anytrue([for database in own.switchovers : database.promote_unplanned]) ? ["rds:PromoteReadReplica"] : [])
        resources = distinct(flatten([for database in own.switchovers : values(database.instance_arns)]))
      },
      {
        sid       = "ReadControlPanels"
        actions   = ["route53-recovery-control-config:DescribeCluster", "route53-recovery-control-config:DescribeControlPanel"]
        resources = length(own.controls) == 0 ? [] : [for type in ["cluster", "controlpanel"] : "arn:${local.partition}:route53-recovery-control::${local.account_id}:${type}/*"]
      },
      {
        sid       = "SwitchRoutingControls"
        actions   = ["route53-recovery-cluster:GetRoutingControlState", "route53-recovery-cluster:UpdateRoutingControlStates"]
        resources = distinct(flatten([for step in own.controls : [for controls in values(step.regions) : [for control in keys(controls) : startswith(control, "arn:") ? control : local.routing_control_arns[control]]]]))
      },
      {
        sid       = "ReadRecords"
        actions   = ["route53:ListResourceRecordSets"]
        resources = distinct([for check in own.health_checks : "arn:${local.partition}:route53:::hostedzone/${check.zone_id}"])
      },
    ]
  }

  role_statements = {
    for key, statements in local.statements : key => [
      for statement in statements : {
        Sid      = statement.sid
        Effect   = "Allow"
        Action   = statement.actions
        Resource = statement.resources
      } if length(statement.resources) > 0
    ]
  }
}
