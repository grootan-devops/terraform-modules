locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  subnet_azs = distinct([for subnet in data.aws_subnet.this : subnet.availability_zone])

  # The Auto Scaling group EKS creates for this node group. Its name is known only after apply.
  asg_name = aws_eks_node_group.this.resources[0].autoscaling_groups[0].name

  asg_dimensions = { AutoScalingGroupName = local.asg_name }

  # Simple alarms use namespace, metric_name, statistic and period. capacity_shortfall uses metric math
  # (metric_queries), so its top-level metric fields stay null, as the alarm module requires.
  alarm_definitions = {
    in_service_below_min = {
      description         = "Fewer nodes are in service than the minimum size for 5 of the last 5 minutes. Check the node group health and the EC2 capacity in the subnets, then the Auto Scaling activity history for failed launches."
      default_threshold   = var.scaling.min_size
      comparison_operator = "LessThanThreshold"
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      treat_missing_data  = "notBreaching"
      namespace           = "AWS/AutoScaling"
      metric_name         = "GroupInServiceInstances"
      statistic           = "Average"
      period              = 60
      dimensions          = local.asg_dimensions
      metric_queries      = {}
    }
    at_max_size = {
      description         = "The node group is at its maximum size for 3 of the last 3 minutes, so it cannot scale out. Raise scaling.max_size if the workload needs more nodes. Disable this alarm when min_size equals max_size, because it is always in alarm then."
      default_threshold   = var.scaling.max_size
      comparison_operator = "GreaterThanOrEqualToThreshold"
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      treat_missing_data  = "notBreaching"
      namespace           = "AWS/AutoScaling"
      metric_name         = "GroupInServiceInstances"
      statistic           = "Maximum"
      period              = 60
      dimensions          = local.asg_dimensions
      metric_queries      = {}
    }
    capacity_shortfall = {
      description         = "Desired capacity is above the in-service node count for 5 of the last 5 minutes. EC2 may lack capacity for the instance types, or the node group cannot launch nodes. Check the Auto Scaling activity history and the instance type availability in the subnets' AZs."
      default_threshold   = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      treat_missing_data  = "notBreaching"
      namespace           = null
      metric_name         = null
      statistic           = null
      period              = null
      dimensions          = {}
      metric_queries = {
        desired = {
          namespace   = "AWS/AutoScaling"
          metric_name = "GroupDesiredCapacity"
          dimensions  = local.asg_dimensions
          stat        = "Average"
          period      = 60
        }
        in_service = {
          namespace   = "AWS/AutoScaling"
          metric_name = "GroupInServiceInstances"
          dimensions  = local.asg_dimensions
          stat        = "Average"
          period      = 60
        }
        shortfall = {
          expression  = "desired - in_service"
          label       = "Capacity shortfall"
          return_data = true
        }
      }
    }
  }

  alarms = {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      comparison_operator = alarm.comparison_operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.default_threshold)
      evaluation_periods  = alarm.evaluation_periods
      datapoints_to_alarm = alarm.datapoints_to_alarm
      treat_missing_data  = alarm.treat_missing_data
      namespace           = alarm.namespace
      metric_name         = alarm.metric_name
      statistic           = alarm.statistic
      period              = alarm.period
      dimensions          = alarm.dimensions
      metric_queries      = alarm.metric_queries
      alarm_actions       = var.alarms.sns_topic_arn == null ? null : [var.alarms.sns_topic_arn]
      ok_actions          = var.alarms.sns_topic_arn == null ? null : [var.alarms.sns_topic_arn]
    }
    if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
