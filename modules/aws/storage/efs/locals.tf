locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  day_names = { for days in [1, 7, 14, 30, 60, 90, 180, 270, 365] : tostring(days) => days == 1 ? "AFTER_1_DAY" : "AFTER_${days}_DAYS" }

  move_policies = var.move_unused_files == null ? {} : { for name, value in {
    transition_to_ia                    = local.day_names[tostring(var.move_unused_files.after_days)]
    transition_to_archive               = var.move_unused_files.archive_after_days > 0 && var.throughput.mode == "elastic" && var.one_zone == null ? local.day_names[tostring(var.move_unused_files.archive_after_days)] : null
    transition_to_primary_storage_class = var.move_unused_files.back_on_access ? "AFTER_1_ACCESS" : null
  } : name => value if value != null }

  client_statements = [
    for label, client in var.clients : {
      Sid       = "Allow${replace(title(replace(label, "-", " ")), " ", "")}"
      Effect    = "Allow"
      Principal = { AWS = client.role_arns }
      Action    = concat(["elasticfilesystem:ClientMount"], client.write ? ["elasticfilesystem:ClientWrite"] : [], client.root ? ["elasticfilesystem:ClientRootAccess"] : [])
      Resource  = aws_efs_file_system.this.arn
      Condition = { for point in client.access_point[*] : "StringEquals" => { "elasticfilesystem:AccessPointArn" = [aws_efs_access_point.this[point].arn] } }
    }
  ]

  everybody_statements = [
    for everybody in [length(var.clients) == 0] : {
      Sid       = "AllowThroughMountTargets"
      Effect    = "Allow"
      Principal = { AWS = ["*"] }
      Action    = concat(["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"], var.allow_root ? ["elasticfilesystem:ClientRootAccess"] : [])
      Resource  = aws_efs_file_system.this.arn
      Condition = { Bool = { "elasticfilesystem:AccessedViaMountTarget" = ["true"] } }
    } if everybody
  ]

  alarm_catalog = {
    io_limit      = { on = true, metric = "PercentIOLimit", statistic = "Maximum", comparison = "GreaterThanOrEqualToThreshold", threshold = 95, periods = 3, extra = {}, text = "The file system ${local.rendered_name} is near its limit of operations and gets slow. Spread the load over more file systems, or make fewer small reads and writes." }
    burst_credits = { on = var.throughput.mode == "bursting", metric = "BurstCreditBalance", statistic = "Minimum", comparison = "LessThanOrEqualToThreshold", threshold = 1000000000000, periods = 3, extra = {}, text = "The file system ${local.rendered_name} uses up its credits and will get slow. Change throughput to elastic." }
    stored_bytes  = { on = true, metric = "StorageBytes", statistic = "Maximum", comparison = "GreaterThanOrEqualToThreshold", threshold = 1000000000000, periods = 1, extra = { StorageClass = "Total" }, text = "The file system ${local.rendered_name} has grown over the size you expect. Look for logs or old files, or raise the threshold." }
    replica_late  = { on = var.replica != null, metric = "TimeSinceLastSync", statistic = "Maximum", comparison = "GreaterThanOrEqualToThreshold", threshold = 3600, periods = 3, extra = { for id in aws_efs_replication_configuration.this[*].destination[0].file_system_id : "DestinationFileSystemId" => id }, text = "The copy of ${local.rendered_name} is late: new files would be lost if you had to use it now. Look at the state of the replication in EFS." }
  }

  alarm_keys = concat(["io_limit", "stored_bytes"], var.throughput.mode == "bursting" ? ["burst_credits"] : [], var.replica != null ? ["replica_late"] : [])

  alarms = {
    for key in local.alarm_keys : key => {
      description         = local.alarm_catalog[key].text
      namespace           = "AWS/EFS"
      metric_name         = local.alarm_catalog[key].metric
      dimensions          = merge({ FileSystemId = aws_efs_file_system.this.id }, local.alarm_catalog[key].extra)
      statistic           = local.alarm_catalog[key].statistic
      period              = key == "stored_bytes" ? 900 : 300
      evaluation_periods  = local.alarm_catalog[key].periods
      datapoints_to_alarm = local.alarm_catalog[key].periods
      comparison_operator = local.alarm_catalog[key].comparison
      threshold           = lookup(var.alarms.thresholds, key, local.alarm_catalog[key].threshold)
      treat_missing_data  = key == "replica_late" ? "breaching" : "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
