locals {
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  account_id = data.aws_caller_identity.current.account_id

  zone_failures = {
    for test, item in var.failure_tests : test => {
      stop-instances = {
        id         = "aws:ec2:stop-instances"
        filters    = { "State.Name" = ["running"], "Placement.AvailabilityZone" = [item.ready_made.zone] }
        parameters = { startInstancesAfterDuration = "PT${item.ready_made.minutes}M", completeIfInstancesTerminated = "true" }
      }
      refuse-new-instances = {
        id         = "aws:ec2:asg-insufficient-instance-capacity-error"
        parameters = { duration = "PT${item.ready_made.minutes}M", availabilityZoneIdentifiers = item.ready_made.zone, percentage = "100" }
      }
      cut-network = {
        id                = "aws:network:disrupt-connectivity"
        target_parameters = { availabilityZoneIdentifier = item.ready_made.zone }
        parameters        = { duration = "PT2M", scope = "all" }
      }
      failover-database = {
        id                = "aws:rds:failover-db-cluster"
        target_parameters = { writerAvailabilityZoneIdentifiers = item.ready_made.zone }
      }
      cut-cache-power = {
        id                = "aws:elasticache:replicationgroup-interrupt-az-power"
        target_parameters = { availabilityZoneIdentifier = item.ready_made.zone }
        parameters        = { duration = "PT${item.ready_made.minutes}M" }
      }
      freeze-disk = {
        id                = "aws:ebs:pause-volume-io"
        target_parameters = { availabilityZoneIdentifier = item.ready_made.zone }
        filters           = { "Attachments.DeleteOnTermination" = ["false"] }
        parameters        = { duration = "PT${item.ready_made.minutes}M" }
        choose            = "COUNT(1)"
        start_after       = ["stop-instances"]
      }
    } if try(item.ready_made.type == "ZONE_OUTAGE", false)
  }

  region_failures = {
    for test, item in var.failure_tests : test => {
      cut-transit-gateway = {
        id         = "aws:network:transit-gateway-disrupt-cross-region-connectivity"
        parameters = { duration = "PT${item.ready_made.minutes}M", region = item.ready_made.region }
      }
      cut-subnets = {
        id         = "aws:network:route-table-disrupt-cross-region-connectivity"
        parameters = { duration = "PT${item.ready_made.minutes}M", region = item.ready_made.region }
      }
      cut-endpoints = {
        id         = "aws:network:disrupt-vpc-endpoint"
        filters    = { "ServiceRegion" = [item.ready_made.region] }
        parameters = { duration = "PT${item.ready_made.minutes}M" }
      }
      pause-bucket-replication = {
        id         = "aws:s3:bucket-pause-replication"
        parameters = { duration = "PT${item.ready_made.minutes}M", region = item.ready_made.region }
      }
      pause-table-replication = {
        id         = "aws:dynamodb:global-table-pause-replication"
        parameters = { duration = "PT${item.ready_made.minutes}M" }
      }
    } if try(item.ready_made.type == "REGION_DISCONNECT", false)
  }

  dependency_failures = {
    for test, item in var.failure_tests : test => {
      block-from-tasks = {
        id = "aws:ecs:task-network-packet-loss"
        parameters = {
          duration                      = "PT${item.ready_made.minutes}M"
          lossPercent                   = "100"
          sources                       = join(",", item.ready_made.dependencies)
          useEcsFaultInjectionEndpoints = "true"
        }
      }
      block-from-instances = {
        id      = "aws:ssm:send-command"
        filters = { "State.Name" = ["running"] }
        parameters = {
          duration           = "PT${item.ready_made.minutes}M"
          documentArn        = "arn:${local.partition}:ssm:${local.region}::document/AWSFIS-Run-Network-Packet-Loss-Sources"
          documentParameters = jsonencode({ DurationSeconds = tostring(item.ready_made.minutes * 60), LossPercent = "100", Sources = join(",", item.ready_made.dependencies), TrafficType = "egress" })
        }
      }
    } if try(item.ready_made.type == "DEPENDENCY_OUTAGE", false)
  }

  ready_made_failures = {
    for test, actions in merge(local.zone_failures, local.region_failures, local.dependency_failures) : test => {
      for name, action in actions : name => {
        id                = action.id
        description       = null
        resource_arns     = []
        tags              = var.failure_tests[test].ready_made.tags
        filters           = try(action.filters, {})
        target_parameters = try(action.target_parameters, {})
        choose            = try(action.choose, "ALL")
        parameters        = try(action.parameters, {})
        start_after       = try(action.start_after, [])
      }
    }
  }

  failure_test_actions = {
    for test, item in var.failure_tests : test => {
      for name, action in merge(try(local.ready_made_failures[test], {}), item.actions) : name => merge(action, {
        target   = local.failure_actions[action.id].target
        type     = local.failure_actions[action.id].type
        sids     = local.failure_actions[action.id].permissions
        document = try(action.parameters["documentArn"], null)
      })
    }
  }

  failure_test_statements = {
    for test, actions in local.failure_test_actions : test => {
      for sid, statement in merge(
        {
          for sid in distinct(flatten([for action in values(actions) : action.sids])) : sid => {
            actions    = local.failure_permissions[sid].actions
            resources  = local.failure_permissions[sid].resources
            conditions = local.failure_permissions[sid].conditions
          } if local.failure_permissions[sid].limit == "none"
        },
        merge([
          for index, name in keys(actions) : {
            for sid in actions[name].sids : "${sid}${index}" => {
              actions   = local.failure_permissions[sid].actions
              resources = contains(["both", "arn"], local.failure_permissions[sid].limit) && length(actions[name].resource_arns) > 0 ? flatten([for suffix in local.failure_permissions[sid].suffixes : [for arn in actions[name].resource_arns : "${arn}${suffix}"]]) : local.failure_permissions[sid].resources
              conditions = concat(
                local.failure_permissions[sid].conditions,
                [for key, value in actions[name].tags : { test = "StringEquals", variable = "aws:ResourceTag/${key}", values = [value] } if local.failure_permissions[sid].limit == "both"],
                [for service in [local.failure_permissions[sid].limit] : { test = "ForAnyValue:StringEquals", variable = "${service}:FisTargetArns", values = actions[name].resource_arns } if !contains(["both", "arn"], service) && length(actions[name].resource_arns) > 0],
              )
            } if local.failure_permissions[sid].limit != "none"
          }
        ]...),
        { for index, name in keys(actions) : "RunDocument${index}" => {
          actions = ["ssm:${actions[name].id == "aws:ssm:send-command" ? "SendCommand" : "StartAutomationExecution"}"]
          resources = concat(
            [actions[name].document],
            [for arn in [actions[name].document] : "${replace(arn, ":document/", ":automation-definition/")}:*" if actions[name].id != "aws:ssm:send-command"],
          )
          conditions = []
        } if actions[name].document != null },
        { for key in anytrue([for action in values(actions) : length(action.tags) > 0]) ? ["FindByTags"] : [] : key => {
          actions    = ["tag:GetResources"]
          resources  = ["*"]
          conditions = []
        } },
        { for key in var.failure_tests[test].lambda_config_arn == null ? [] : ["WriteFunctionFaults"] : key => {
          actions    = ["s3:PutObject", "s3:DeleteObject"]
          resources  = ["${trimsuffix(var.failure_tests[test].lambda_config_arn, "/")}/*"]
          conditions = []
        } },
        ) : sid => merge(statement, {
          resources = [for arn in statement.resources : replace(arn, ":ACCOUNT:", length(var.failure_tests[test].other_account_roles) > 0 ? ":*:" : ":${local.account_id}:")]
      })
    }
  }

  failure_role_statements = {
    for test, item in var.failure_tests : test => merge(
      { for sid, statement in local.failure_test_statements[test] : sid => statement if length(item.other_account_roles) == 0 },
      { for sid in length(item.other_account_roles) > 0 ? ["UseOtherAccounts"] : [] : sid => {
        actions    = ["sts:AssumeRole"]
        resources  = [for role in values(item.other_account_roles) : role.role_arn]
        conditions = []
      } },
      { for sid in var.failure_test_logs.create ? ["WriteLogs"] : [] : sid => {
        actions    = ["logs:CreateLogDelivery", "logs:PutResourcePolicy", "logs:DescribeResourcePolicies", "logs:DescribeLogGroups"]
        resources  = ["*"]
        conditions = []
      } },
      { for sid in item.report == null ? [] : ["WriteReport"] : sid => {
        actions    = ["s3:PutObject", "s3:GetObject"]
        resources  = ["arn:${local.partition}:s3:::${item.report.bucket_name}/${item.report.prefix}/*"]
        conditions = []
      } },
      { for sid in try(item.report.kms_key_arn, null) == null ? [] : ["EncryptReport"] : sid => {
        actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
        resources  = [item.report.kms_key_arn]
        conditions = []
      } },
      { for sid in try(item.report.dashboard_arn, null) == null ? [] : ["ReadDashboard"] : sid => {
        actions    = ["cloudwatch:GetDashboard"]
        resources  = [item.report.dashboard_arn]
        conditions = []
      } },
      { for sid in try(item.report.dashboard_arn, null) == null ? [] : ["DrawDashboard"] : sid => {
        actions    = ["cloudwatch:GetMetricWidgetImage"]
        resources  = ["*"]
        conditions = []
      } },
    ) if item.role == null
  }

  failure_schedules = { for test, item in var.failure_tests : test => item.schedule if item.schedule != null }

  failure_schedule_statements = {
    for test in keys(local.failure_schedules) : test => merge(
      {
        StartTest = {
          actions = ["fis:StartExperiment"]
          resources = [
            "arn:${local.partition}:fis:${local.region}:${local.account_id}:experiment-template/${aws_fis_experiment_template.this[test].id}",
            "arn:${local.partition}:fis:${local.region}:${local.account_id}:experiment/*",
          ]
        }
      },
      { for sid in var.encryption == "customer_key" ? ["ReadSchedule"] : [] : sid => {
        actions   = ["kms:Decrypt"]
        resources = [local.kms_key_arn]
      } },
    )
  }

  failure_role_needs_policy = {
    for test, item in var.failure_tests : test => anytrue([
      var.failure_test_logs.create,
      item.report != null,
      length(item.other_account_roles) > 0,
      length(flatten([for action in values(local.failure_test_actions[test]) : action.sids])) > 0,
    ])
  }

  failure_test_accounts = merge([
    for test, item in var.failure_tests : {
      for label, role in item == null ? {} : item.other_account_roles : "${test}/${label}" => merge(role, { test = test })
    }
  ]...)

  failure_logs_created = var.failure_test_logs.create && length(var.failure_tests) > 0
}
