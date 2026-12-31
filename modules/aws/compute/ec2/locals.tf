locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  short_name    = length(local.rendered_name) <= 40 ? local.rendered_name : "${substr(local.rendered_name, 0, 31)}-${substr(sha256(local.rendered_name), 0, 8)}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  single = { for key, value in { this = var.single } : key => value if value != null }
  group  = { for key, value in { this = var.group } : key => value if value != null }

  subnet_ids     = concat([for single in values(local.single) : single.subnet_id], flatten([for group in values(local.group) : group.subnet_ids]))
  instance_types = concat([var.instance_type], flatten([for group in values(local.group) : group.other_instance_types]))
  burstable      = startswith(var.instance_type, "t")
  arm            = can(regex("^(a1|[a-z]+[0-9]+g[a-z]*)\\.", var.instance_type))
  key_name       = var.key_name == null || var.key_name == "" ? null : var.key_name

  image_parameter = var.image.ssm_parameter_name != null ? var.image.ssm_parameter_name : "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-${local.arm ? "arm64" : "x86_64"}"
  image_choice    = var.image.id != null ? var.image.id : local.image_parameter
  image_id        = var.image.id != null ? var.image.id : one(data.aws_ssm_parameter.image[*].insecure_value)
  image_owners    = concat(["self", "amazon", "aws-marketplace"], var.image.owner_id[*])

  cpu_switches = {
    for name in ["nested_virtualization", "sev_snp"] : name =>
    var.cpu_options == null ? null : var.cpu_options[name] == null ? null : var.cpu_options[name] ? "enabled" : "disabled"
  }

  metadata_ipv6 = var.metadata.ipv6 == null ? null : var.metadata.ipv6 ? "enabled" : "disabled"
  primary_ipv6  = try(var.ipv6.primary, false) ? true : null

  disk_limits = {
    gp3 = { min_size = 1, max_size = 65536, min_iops = 3000, max_iops = 80000, iops_per_gib = 500 }
    io2 = { min_size = 4, max_size = 65536, min_iops = 100, max_iops = 256000, iops_per_gib = 1000 }
    st1 = { min_size = 125, max_size = 16384, min_iops = 0, max_iops = 0, iops_per_gib = 0 }
    sc1 = { min_size = 125, max_size = 16384, min_iops = 0, max_iops = 0, iops_per_gib = 0 }
  }

  single_disks    = var.single == null ? {} : var.data_disks
  network_cards   = var.single == null ? {} : var.single.network_cards
  placement_group = var.placement.strategy != null ? one(aws_placement_group.this[*].name) : var.placement.group_name

  schedule_actions = {
    for action, call in { start = "startInstances", stop = "stopInstances" } : action => {
      call                      = call
      expression                = var.single.schedule[action]
      timezone                  = var.single.schedule.timezone
    } if try(var.single.schedule[action], null) != null
  }

  schedule_key_statements = {
    for sid, statement in {
      UseDiskKey = {
        actions    = ["kms:CreateGrant"]
        conditions = [{ test = "Bool", variable = "kms:GrantIsForAWSResource", values = ["true"] }]
      }
      ReadSchedule = {
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:scheduler:schedule:arn", values = ["arn:${local.partition}:scheduler:${local.region}:${local.account_id}:schedule/default/${local.short_name}-ec2-*"] }]
      }
    } : sid => merge(statement, { resources = [var.kms_key_arn] }) if var.encryption == "customer_key"
  }

  schedule_statements = merge(
    {
      StartAndStop = {
        actions   = ["ec2:StartInstances", "ec2:StopInstances"]
        resources = [for instance in values(aws_instance.this) : instance.arn]
      }
    },
    local.schedule_key_statements,
  )

  week_days = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

  maintenance_blocks = flatten([
    for time in values(var.maintenance_times) : [
      for day in local.week_days : { start = index(local.week_days, day) * 24 + time.start_hour, hours = time.hours } if contains(time.days, day)
    ]
  ])

  maintenance_ranges = [
    for block in local.maintenance_blocks : {
      StartWeekDay = local.week_days[floor(block.start / 24)]
      StartHour    = block.start % 24
      EndWeekDay   = local.week_days[floor((block.start + block.hours) / 24) % 7]
      EndHour      = (block.start + block.hours) % 24
    }
  ]

  maintenance_window_id = one([for window in aws_cloudcontrolapi_resource.maintenance : element(split("/", window.id), -1)])

  maintenance_statements = merge(
    {
      ConnectWindow = {
        actions   = ["ec2:AssociateInstanceEventWindow"]
        resources = ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:instance-event-window/${coalesce(local.maintenance_window_id, "none")}"]
      }
    },
    { for sid, statement in local.schedule_key_statements : sid => statement if sid == "ReadSchedule" },
  )

  reservation_subnets = try(var.capacity_reservation.create, false) ? { for index in range(length(local.subnet_ids)) : tostring(index) => index } : {}
  reservation_ids     = concat([for reservation in values(aws_ec2_capacity_reservation.this) : reservation.id], try(var.capacity_reservation.ids, []))

  mixed = var.spot != null || length(try(var.group.other_instance_types, [])) > 0

  managed_policy_arns = concat(var.session_manager ? ["arn:${local.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"] : [], var.managed_policy_arns)
  role_name           = var.role == null ? one(module.role[*].name) : element(split("/", var.role.arn), -1)
  role_arn            = var.role == null ? one(module.role[*].arn) : var.role.arn

  hooks = {
    for label, hook in var.lifecycle_hooks : label => {
      transition = hook.on == "launch" ? "autoscaling:EC2_INSTANCE_LAUNCHING" : "autoscaling:EC2_INSTANCE_TERMINATING"
      result     = hook.if_no_answer
      timeout    = hook.wait_seconds
      metadata   = hook.metadata
      target_arn = try(hook.notify.target_arn, null)
      role_arn   = try(hook.notify.role_arn, null)
    }
  }

  event_names = var.group == null ? {
    running    = "running"
    stopped    = "stopped"
    terminated = "terminated"
    } : {
    launched           = "EC2 Instance Launch Successful"
    launch_failed      = "EC2 Instance Launch Unsuccessful"
    terminated         = "EC2 Instance Terminate Successful"
    terminate_failed   = "EC2 Instance Terminate Unsuccessful"
    update_started     = "EC2 Auto Scaling Instance Refresh Started"
    update_succeeded   = "EC2 Auto Scaling Instance Refresh Succeeded"
    update_failed      = "EC2 Auto Scaling Instance Refresh Failed"
    update_rolled_back = "EC2 Auto Scaling Instance Refresh Rollback Succeeded"
  }

  default_events = var.group == null ? ["stopped", "terminated"] : ["launch_failed", "terminate_failed", "update_failed", "update_rolled_back"]

  alert_values = {
    for label, alert in var.alerts : label => flatten([
      for event in sort(alert.events == null ? local.default_events : alert.events) :
      event == "update_failed" ? [local.event_names[event], "EC2 Auto Scaling Instance Refresh Rollback Failed"] : [local.event_names[event]]
    ])
  }

  alert_patterns = {
    for label, values in local.alert_values : label => var.group == null ? jsonencode({
      source      = ["aws.ec2"]
      detail-type = ["EC2 Instance State-change Notification"]
      detail      = { instance-id = [for instance in aws_instance.this : instance.id], state = values }
      }) : jsonencode({
      source      = ["aws.autoscaling"]
      detail-type = values
      detail      = { AutoScalingGroupName = [for group in aws_autoscaling_group.this : group.name] }
    })
  }

  alarm_catalog = {
    cpu              = { on = true, namespace = "AWS/EC2", metric = "CPUUtilization", statistic = "Average", comparison = "GreaterThanOrEqualToThreshold", threshold = 90, period = 300, periods = 3, missing = "notBreaching", text = "The CPU of ${local.rendered_name} is nearly full. Look at what uses it, or take a larger type or more servers." }
    status_check     = { on = true, namespace = "AWS/EC2", metric = "StatusCheckFailed", statistic = "Maximum", comparison = "GreaterThanOrEqualToThreshold", threshold = 1, period = 60, periods = 3, missing = "notBreaching", text = "A server of ${local.rendered_name} fails its check. Look at the system log. If the system of the server hangs, restart it. AWS moves it only when the hardware is broken." }
    disk_check       = { on = true, namespace = "AWS/EC2", metric = "StatusCheckFailed_AttachedEBS", statistic = "Maximum", comparison = "GreaterThanOrEqualToThreshold", threshold = 1, period = 60, periods = 3, missing = "notBreaching", text = "A server of ${local.rendered_name} cannot reach a disk. Look at the disks in EC2 and at the AWS Health Dashboard." }
    surplus_credits  = { on = local.burstable && var.cpu_credits != "standard", namespace = "AWS/EC2", metric = "CPUSurplusCreditsCharged", statistic = "Maximum", comparison = "GreaterThanOrEqualToThreshold", threshold = 1, period = 300, periods = 3, missing = "notBreaching", text = "${local.rendered_name} uses more CPU than its type includes, and you pay extra for it. Take a larger type, or one that is not a t type." }
    servers_low      = { on = try(var.group.min_size > 0, false), namespace = "AWS/AutoScaling", metric = "GroupInServiceInstances", statistic = "Minimum", comparison = "LessThanThreshold", threshold = try(var.group.min_size, 1), period = 60, periods = 5, missing = "breaching", text = "${local.rendered_name} has fewer running servers than min_size. Look at the activity of the Auto Scaling group for the reason." }
    max_size_reached = { on = try(var.group.max_size > var.group.min_size, false), namespace = "AWS/AutoScaling", metric = "GroupInServiceInstances", statistic = "Minimum", comparison = "GreaterThanOrEqualToThreshold", threshold = try(var.group.max_size, 1), period = 300, periods = 3, missing = "notBreaching", text = "${local.rendered_name} runs with max_size servers and cannot grow. Raise max_size, or look for the reason of the load." }
  }

  alarm_keys = [for key, alarm in local.alarm_catalog : key if alarm.on]

  alarm_dimensions = merge(
    { for instance in values(aws_instance.this) : "InstanceId" => instance.id },
    { for group in values(aws_autoscaling_group.this) : "AutoScalingGroupName" => group.name },
  )

  alarms = {
    for key in local.alarm_keys : key => {
      description         = local.alarm_catalog[key].text
      namespace           = local.alarm_catalog[key].namespace
      metric_name         = local.alarm_catalog[key].metric
      dimensions          = local.alarm_dimensions
      statistic           = local.alarm_catalog[key].statistic
      period              = local.alarm_catalog[key].period
      evaluation_periods  = local.alarm_catalog[key].periods
      datapoints_to_alarm = local.alarm_catalog[key].periods
      comparison_operator = local.alarm_catalog[key].comparison
      threshold           = lookup(var.alarms.thresholds, key, local.alarm_catalog[key].threshold)
      treat_missing_data  = local.alarm_catalog[key].missing
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
