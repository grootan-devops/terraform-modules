locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # AWS Backup selects volumes by this tag. It is put on volumes only, so the selection cannot also
  # match the instances (AWS Backup supports EC2 instances as a resource type of their own).
  backup_tag  = var.backup.create ? { key = "Backup", value = local.rendered_name } : null
  volume_tags = var.backup.create ? merge(var.tags, { Backup = local.rendered_name }, local.governance_tags) : local.tags

  # storage/backup inputs: one daily rule, an optional copy, and one selection by the volume tag only
  # (no resources list; AWS does not document resources and conditions combined in one selection).
  backup_vault = {
    create = var.backup.vault == "create"
    arn    = var.backup.vault_arn
  }

  backup_rules = {
    daily = {
      schedule  = var.backup.schedule
      lifecycle = { delete_after = var.backup.retention_days }
      copy_actions = {
        for arn in compact([var.backup.copy_to_vault_arn]) : "copy" => {
          destination_vault_arn = arn
          lifecycle             = { delete_after = var.backup.retention_days }
        }
      }
    }
  }

  backup_selections = {
    ebs = {
      conditions = {
        string_equals = [{ key = "aws:ResourceTag/Backup", value = local.rendered_name }]
      }
    }
  }

  resolved_ami_id  = var.image.id != null ? var.image.id : one(data.aws_ssm_parameter.ami[*].insecure_value)
  root_device_name = data.aws_ami.this.root_device_name

  # Keyed by list index so the keys are known at plan even when the IDs come from another module.
  subnet_map = { for index, id in var.network.subnet_ids : tostring(index) => id }

  spot_share          = var.purchase.on_demand_percentage_above_base != null && try(var.purchase.on_demand_percentage_above_base < 100, false)
  use_mixed_instances = length(var.instance.types) > 1 || anytrue([for value in values(var.purchase) : value != null])

  health_check_type = coalesce(var.group.health_check_type, length(var.target_group_arns) > 0 ? "ELB" : "EC2")

  instance_role_service       = "ec2.${data.aws_partition.current.dns_suffix}"
  default_managed_policy_arns = { ssm = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore" }
  managed_policy_arns         = var.instance_profile.managed_policy_arns == null ? local.default_managed_policy_arns : var.instance_profile.managed_policy_arns

  # Passed to module.role; a local so the unit test can check the value while the child is overridden.
  role_permissions_boundary_arn = var.permissions_boundary_arn

  create_role = var.instance_profile.role_name == null
  role_name   = local.create_role ? module.role[0].name : var.instance_profile.role_name
  role_arn    = local.create_role ? module.role[0].arn : data.aws_iam_role.existing[0].arn

  security_group_ids = concat(aws_security_group.this[*].id, var.network.security_group_ids)

  # Alarms. Default thresholds; a caller overrides one by key in alarms.thresholds.
  alarm_catalog = {
    in_service_instances_low = {
      present             = var.group.min_size >= 1
      description         = "Auto Scaling group ${local.rendered_name} has fewer in-service instances than its minimum for 5 minutes. Check the group activity history for failed launches (capacity, quota, AMI, key or subnet errors) and the instance health checks; fix the cause or roll back the last launch template change."
      namespace           = "AWS/AutoScaling"
      metric_name         = "GroupInServiceInstances"
      statistic           = "Minimum"
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      comparison_operator = "LessThanThreshold"
      threshold           = lookup(var.alarms.thresholds, "in_service_instances_low", var.group.min_size)
      treat_missing_data  = "breaching"
    }
    max_capacity_reached = {
      present             = var.group.max_size > var.group.min_size
      description         = "Auto Scaling group ${local.rendered_name} has run at its maximum size for 15 minutes and cannot scale out further. Check the load and the scaling policies; raise group.max_size or use larger instance types."
      namespace           = "AWS/AutoScaling"
      metric_name         = "GroupInServiceInstances"
      statistic           = "Maximum"
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, "max_capacity_reached", var.group.max_size)
      treat_missing_data  = "notBreaching"
    }
    status_check_failed = {
      present             = true
      description         = "An instance of Auto Scaling group ${local.rendered_name} failed an EC2 status check for 2 minutes. The group replaces it when health_check_type is EC2 or ELB; if it repeats, check the system log, the AMI and user data, and the AWS Health Dashboard."
      namespace           = "AWS/EC2"
      metric_name         = "StatusCheckFailed"
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = 2
      datapoints_to_alarm = 2
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, "status_check_failed", 1)
      treat_missing_data  = "notBreaching"
    }
    cpu_high = {
      present             = true
      description         = "Average CPU of Auto Scaling group ${local.rendered_name} is above the threshold for 15 minutes. Check the workload and the scaling policies (management/auto-scaling); scale out or use larger instance types. Burstable types may be out of CPU credits."
      namespace           = "AWS/EC2"
      metric_name         = "CPUUtilization"
      statistic           = "Average"
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanThreshold"
      threshold           = lookup(var.alarms.thresholds, "cpu_high", 90)
      treat_missing_data  = "notBreaching"
    }
  }

  alarm_definitions = {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.description
      namespace           = alarm.namespace
      metric_name         = alarm.metric_name
      dimensions          = { AutoScalingGroupName = aws_autoscaling_group.this.name }
      statistic           = alarm.statistic
      period              = alarm.period
      evaluation_periods  = alarm.evaluation_periods
      datapoints_to_alarm = alarm.datapoints_to_alarm
      comparison_operator = alarm.comparison_operator
      threshold           = alarm.threshold
      treat_missing_data  = alarm.treat_missing_data
    } if alarm.present && !contains(var.alarms.disabled, key)
  }
}
