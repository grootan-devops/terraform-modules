locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  account_id    = data.aws_caller_identity.current.account_id
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  document_refs = distinct(concat(
    flatten([for association in values(var.associations) : [association.document, association.runbook]]),
    flatten([for window in values(var.maintenance_windows) : [for task in values(window.tasks) : [task.document, task.runbook]]]),
  ))

  document_names = {
    for ref in local.document_refs : ref => contains(keys(var.documents), ref) ? aws_ssm_document.this[ref].name : ref if ref != null
  }

  document_arns = {
    for ref in local.document_refs : ref => (
      contains(keys(var.documents), ref) ? aws_ssm_document.this[ref].arn :
      startswith(ref, "arn:") ? ref :
      "arn:${local.partition}:ssm:${local.region}:${can(regex("^(AWS|Amazon)", ref)) ? "" : local.account_id}:document/${ref}"
    ) if ref != null
  }

  calendar_refs = distinct(flatten([for association in values(var.associations) : tolist(association.calendars) if association.calendars != null]))

  calendar_arns = { for ref in local.calendar_refs : ref => contains(keys(var.documents), ref) ? aws_ssm_document.this[ref].arn : ref }

  node_arns = [
    "arn:${local.partition}:ec2:${local.region}:${local.account_id}:instance/*",
    "arn:${local.partition}:ssm:${local.region}:${local.account_id}:managed-instance/*",
  ]
}

locals {
  association_targets = {
    for key, association in var.associations : key => association.targets == null ? [] : concat(
      [for all in [association.targets.all_nodes] : { key = "InstanceIds", values = ["*"] } if all],
      [for ids in [association.targets.node_ids] : { key = "InstanceIds", values = ids } if length(ids) > 0],
      [for tag, values in association.targets.tags : { key = "tag:${tag}", values = values }],
      [for group in association.targets.resource_group[*] : { key = "resource-groups:Name", values = [group] }],
    )
  }
}

locals {
  window_targets = {
    for key, window in var.maintenance_windows : key => window.targets == null ? [] : concat(
      [for ids in [window.targets.node_ids] : { key = "InstanceIds", values = ids } if length(ids) > 0],
      [for tag, values in window.targets.tags : { key = "tag:${tag}", values = values }],
      [for group in window.targets.resource_group[*] : { key = "resource-groups:Name", values = [group] }],
    )
  }

  window_tasks = merge([
    for window_key, window in var.maintenance_windows : {
      for task_key, task in window.tasks : "${window_key}/${task_key}" => merge(task, {
        window       = window_key
        name         = task_key
        type         = task.document != null ? "RUN_COMMAND" : "AUTOMATION"
        with_targets = window.targets != null && !task.run_once
      })
    }
  ]...)
}

locals {
  tasks_by_type = {
    for type in ["RUN_COMMAND", "AUTOMATION"] : type => { for key, task in local.window_tasks : key => task if task.type == type }
  }

  runbooks_in_use = length(local.tasks_by_type["AUTOMATION"]) + length([for association in values(var.associations) : association if association.runbook != null]) > 0

  automation_role_in_use  = local.runbooks_in_use && (var.roles.automation.role != null || length(var.roles.automation.statements) + length(var.roles.automation.managed_policy_arns) > 0)
  create_automation_role  = local.automation_role_in_use && var.roles.automation.role == null
  create_window_role      = length(local.window_tasks) > 0 && var.roles.maintenance_window.role == null
  automation_role_arn     = var.roles.automation.role == null ? one(module.automation_role[*].arn) : var.roles.automation.role.arn
  window_role_arn         = var.roles.maintenance_window.role == null ? one(module.window_role[*].arn) : var.roles.maintenance_window.role.arn
  windows_with_tags       = length(flatten([for window in values(var.maintenance_windows) : keys(window.targets.tags) if window.targets != null])) > 0
  windows_resource_groups = distinct([for window in values(var.maintenance_windows) : window.targets.resource_group if try(window.targets.resource_group, null) != null])

  automation_executions = "arn:${local.partition}:ssm:${local.region}:${local.account_id}:automation-execution/*"

  window_statements = {
    for sid, statement in {
      RunDocuments = {
        used       = length(local.tasks_by_type["RUN_COMMAND"]) > 0
        actions    = ["ssm:SendCommand"]
        resources  = concat(distinct([for task in values(local.tasks_by_type["RUN_COMMAND"]) : local.document_arns[task.document]]), local.node_arns)
        conditions = []
      }

      FollowCommands = {
        used       = length(local.tasks_by_type["RUN_COMMAND"]) > 0
        actions    = ["ssm:CancelCommand", "ssm:DescribeInstanceInformation", "ssm:GetCommandInvocation", "ssm:ListCommandInvocations", "ssm:ListCommands"]
        resources  = ["*"]
        conditions = []
      }

      StartRunbooks = {
        used       = length(local.tasks_by_type["AUTOMATION"]) > 0
        actions    = ["ssm:StartAutomationExecution"]
        resources  = concat(distinct([for task in values(local.tasks_by_type["AUTOMATION"]) : local.document_arns[task.runbook]]), [local.automation_executions])
        conditions = []
      }

      FollowRunbooks = {
        used       = length(local.tasks_by_type["AUTOMATION"]) > 0
        actions    = ["ssm:GetAutomationExecution"]
        resources  = [local.automation_executions]
        conditions = []
      }

      PassAutomationRole = {
        used       = length(local.tasks_by_type["AUTOMATION"]) > 0 && local.automation_role_in_use
        actions    = ["iam:PassRole"]
        resources  = [local.automation_role_arn]
        conditions = [{ test = "StringEquals", variable = "iam:PassedToService", values = ["ssm.amazonaws.com"] }]
      }

      FindNodes = {
        used       = local.windows_with_tags || length(local.windows_resource_groups) > 0
        actions    = concat(["tag:GetResources"], length(local.windows_resource_groups) == 0 ? [] : ["resource-groups:ListGroups"])
        resources  = ["*"]
        conditions = []
      }

      ReadGroups = {
        used       = length(local.windows_resource_groups) > 0
        actions    = ["resource-groups:ListGroupResources"]
        resources  = [for group in local.windows_resource_groups : "arn:${local.partition}:resource-groups:${local.region}:${local.account_id}:group/${group}"]
        conditions = []
      }
    } : sid => { actions = statement.actions, resources = statement.resources, conditions = statement.conditions } if statement.used
  }
}

locals {
  output_places = distinct([
    for place in concat(
      [for association in values(var.associations) : association.output],
      [for task in values(local.tasks_by_type["RUN_COMMAND"]) : task.output],
    ) : { bucket = place.bucket_name, prefix = place.prefix == null ? "" : place.prefix, kms_key_arn = place.kms_key_arn } if place != null
  ])

  node_policy_needed = var.task_logs.create || length(local.output_places) > 0

  node_statements = concat(
    [
      for arn in module.task_log_group[*].arn : {
        Sid      = "WriteLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]
        Resource = [arn, "${arn}:*"]
      }
    ],
    [
      for resource in ["*"] : {
        Sid      = "FindLogGroups"
        Effect   = "Allow"
        Action   = ["logs:DescribeLogGroups"]
        Resource = [resource]
      } if var.task_logs.create
    ],
    [
      for places in [local.output_places] : {
        Sid      = "WriteOutput"
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = distinct([for place in places : "arn:${local.partition}:s3:::${place.bucket}/${place.prefix}*"])
      } if length(places) > 0
    ],
    [
      for places in [local.output_places] : {
        Sid      = "CheckBuckets"
        Effect   = "Allow"
        Action   = ["s3:GetEncryptionConfiguration"]
        Resource = distinct([for place in places : "arn:${local.partition}:s3:::${place.bucket}"])
      } if length(places) > 0
    ],
    [
      for arns in [distinct([for place in local.output_places : place.kms_key_arn if place.kms_key_arn != null])] : {
        Sid       = "KeysOfOutput"
        Effect    = "Allow"
        Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = arns
        Condition = { StringLike = { "kms:ViaService" = ["s3.*.${data.aws_partition.current.dns_suffix}"] } }
      } if length(arns) > 0
    ],
  )
}
