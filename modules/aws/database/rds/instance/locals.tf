locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  instance_name = coalesce(var.instance_name, local.rendered_name)
  region        = data.aws_region.current.region
  partition     = data.aws_partition.current.partition
  account_id    = data.aws_caller_identity.current.account_id
  arn_prefix    = "arn:${local.partition}:rds:${local.region}:${local.account_id}:db:"

  family                  = split("-", var.engine)[0]
  open_source             = contains(["postgres", "mysql", "mariadb"], local.family)
  mysql_like              = contains(["mysql", "mariadb"], local.family)
  extended_support_exists = contains(["postgres", "mysql"], local.family)
  default_port            = { postgres = 5432, mysql = 3306, mariadb = 3306, oracle = 1521, sqlserver = 1433, db2 = 50000 }[local.family]
  port                    = coalesce(var.port, local.default_port)
  iam_login               = local.open_source ? var.iam_login : null

  license_models = lookup({
    oracle-ee        = ["bring-your-own-license"]
    oracle-ee-cdb    = ["bring-your-own-license"]
    oracle-se2       = ["license-included", "bring-your-own-license"]
    oracle-se2-cdb   = ["license-included", "bring-your-own-license"]
    sqlserver-ee     = ["license-included", "bring-your-own-media"]
    sqlserver-se     = ["license-included", "bring-your-own-media"]
    sqlserver-web    = ["license-included"]
    sqlserver-ex     = ["license-included"]
    sqlserver-dev-ee = ["bring-your-own-license"]
    sqlserver-dev-se = ["bring-your-own-license"]
    db2-ae           = ["bring-your-own-license", "marketplace-license"]
    db2-se           = ["bring-your-own-license", "marketplace-license"]
    db2-ce           = ["bring-your-own-license"]
  }, var.engine, [])
  license_model = var.replica_of != null || local.open_source ? null : var.license_model != null ? var.license_model : one(slice(local.license_models, 0, 1))

  replicas_possible = local.open_source || local.family == "db2" || contains(["oracle-ee", "oracle-ee-cdb", "sqlserver-ee"], var.engine)
  has_replica_mode  = contains(["oracle", "db2"], local.family)
  proxy_possible    = local.open_source || contains(["sqlserver-ee", "sqlserver-se", "sqlserver-web", "sqlserver-ex"], var.engine)
  proxy_iam_users   = try(var.proxy.iam_users, null) == null ? var.iam_users : var.proxy.iam_users
  password_length   = { postgres = 128, mysql = 41, mariadb = 41, oracle = startswith(var.engine_version, "19") ? 30 : 300, sqlserver = 128, db2 = 255 }[local.family]
  password_pattern  = local.family == "oracle" ? "^[!#-%(-.0-?A-~]{8,${local.password_length}}$" : "^[!#-.0-?A-~]{8,${local.password_length}}$"
  password_refused  = local.family == "oracle" ? "space, /, \", @, & and '" : "space, /, \" and @"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  replica_names  = { for label in keys(var.replicas) : label => "${local.instance_name}-${label}" }
  instance_names = concat([local.instance_name], values(local.replica_names))

  version_parts_of_major = contains(["postgres", "oracle"], local.family) ? 1 : 2
  version_parts          = split(".", var.engine_version)
  major_version          = join(".", slice(local.version_parts, 0, min(local.version_parts_of_major, length(local.version_parts))))
  group_family           = local.open_source ? "${var.engine}${local.major_version}" : "${var.engine}-${replace(local.major_version, ".00", ".0")}"
  group_name             = "${local.instance_name}-${var.engine}-${replace(local.major_version, ".", "-")}"

  largest_disk   = local.family == "sqlserver" && var.storage.type != "io2" ? 16384 : 65536
  gp3_large_from = { postgres = 400, mysql = 400, mariadb = 400, oracle = 200, sqlserver = 20, db2 = 400 }[local.family]
  gp3_iops       = local.family == "sqlserver" ? [3000, 80000] : [12000, 64000]
  gp3_throughput = local.family == "sqlserver" ? [125, 2000] : [500, 4000]
  max_size_gb    = var.storage.max_size_gb != null ? var.storage.max_size_gb : var.storage.size_gb * 1.1 > local.largest_disk ? 0 : min(var.storage.size_gb * 2, local.largest_disk)
  large_gp3      = local.family != "sqlserver" && var.storage.type == "gp3" && var.storage.size_gb >= local.gp3_large_from
  iops           = local.large_gp3 ? coalesce(var.storage.iops, 12000) : var.storage.iops
  throughput     = local.large_gp3 ? coalesce(var.storage.throughput, max(500, local.mysql_like ? ceil(local.iops / 64) : 0)) : var.storage.throughput

  insights_supported = {
    for label, class in merge({ main = var.instance_class }, { for label, replica in var.replicas : "replica/${label}" => coalesce(replica.instance_class, var.instance_class) }) : label => !local.mysql_like || !can(regex("^db\\.t[0-9][a-z]*\\.(micro|small)$", class))
  }
  insights_enabled   = { for label, supported in local.insights_supported : label => supported && var.insights != "off" }
  insights_mode      = var.insights == "advanced" ? "advanced" : "standard"
  insights_retention = var.insights == "advanced" ? 465 : 7

  monitoring_on       = var.enhanced_monitoring.interval_seconds > 0
  monitoring_role_arn = local.monitoring_on ? (var.role == null ? module.role[0].arn : var.role.arn) : null
  monitoring_group    = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:RDSOSMetrics"
  monitoring_sources  = [for name in local.instance_names : "${local.arn_prefix}${name}"]

  monitoring_statements = [
    {
      Sid      = "MakeLogGroup"
      Effect   = "Allow"
      Action   = ["logs:CreateLogGroup", "logs:PutRetentionPolicy"]
      Resource = local.monitoring_group
    },
    {
      Sid      = "WriteLogStreams"
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:GetLogEvents", "logs:PutLogEvents"]
      Resource = "${local.monitoring_group}:log-stream:*"
    },
  ]

  log_type_choices = {
    postgres  = ["postgresql", "upgrade", "iam-db-auth-error"]
    mysql     = ["error", "slowquery", "general", "audit", "iam-db-auth-error"]
    mariadb   = ["error", "slowquery", "general", "audit", "iam-db-auth-error"]
    oracle    = ["alert", "audit", "listener", "trace"]
    sqlserver = ["error", "agent"]
    db2       = ["diag.log", "notify.log", "slowquery"]
  }[local.family]
  log_types = var.logs.create ? coalesce(var.logs.types, toset(slice(local.log_type_choices, 0, 1))) : toset([])
  log_group_names = local.family != "sqlserver" ? local.instance_names : concat(
    ["${local.instance_name}.node1"], contains(["sqlserver-ex", "sqlserver-dev-se"], var.engine) ? [] : ["${local.instance_name}.node2"], [for name in values(local.replica_names) : "${name}.node1"],
  )
  log_groups = merge([for name in local.log_group_names : { for type in local.log_types : "${name}/${lookup({ "diag.log" = "diagnostic", "notify.log" = "notify" }, type, type)}" => type }]...)
  audit_on   = local.mysql_like && contains(local.log_types, "audit")

  option_choices = lookup({
    oracle-ee        = ["APEX", "APEX-DEV", "EFS_INTEGRATION", "JVM", "NATIVE_NETWORK_ENCRYPTION", "OEM", "OLS", "S3_INTEGRATION", "SPATIAL", "SQLT", "SSL", "TDE", "Timezone", "TIMEZONE_FILE_AUTOUPGRADE", "UTL_MAIL"]
    oracle-ee-cdb    = ["APEX", "APEX-DEV", "EFS_INTEGRATION", "JVM", "NATIVE_NETWORK_ENCRYPTION", "OEM", "OLS", "S3_INTEGRATION", "SPATIAL", "SQLT", "SSL", "TDE", "Timezone", "TIMEZONE_FILE_AUTOUPGRADE", "UTL_MAIL"]
    oracle-se2       = ["APEX", "APEX-DEV", "EFS_INTEGRATION", "JVM", "NATIVE_NETWORK_ENCRYPTION", "OEM", "S3_INTEGRATION", "SPATIAL", "SQLT", "SSL", "Timezone", "TIMEZONE_FILE_AUTOUPGRADE", "UTL_MAIL"]
    oracle-se2-cdb   = ["APEX", "APEX-DEV", "EFS_INTEGRATION", "JVM", "NATIVE_NETWORK_ENCRYPTION", "OEM", "S3_INTEGRATION", "SPATIAL", "SQLT", "SSL", "Timezone", "TIMEZONE_FILE_AUTOUPGRADE", "UTL_MAIL"]
    sqlserver-ee     = ["MSDTC", "ODBC_TERADATA", "OLEDB_ORACLE", "RESOURCE_GOVERNOR", "SQLSERVER_AUDIT", "SQLSERVER_BACKUP_RESTORE", "SSAS", "SSIS", "SSRS", "TDE"]
    sqlserver-se     = ["MSDTC", "ODBC_TERADATA", "OLEDB_ORACLE", "RESOURCE_GOVERNOR", "SQLSERVER_AUDIT", "SQLSERVER_BACKUP_RESTORE", "SSAS", "SSIS", "SSRS", "TDE"]
    sqlserver-web    = ["MSDTC", "SQLSERVER_AUDIT", "SQLSERVER_BACKUP_RESTORE"]
    sqlserver-ex     = ["MSDTC", "SQLSERVER_AUDIT", "SQLSERVER_BACKUP_RESTORE"]
    sqlserver-dev-ee = ["MSDTC", "RESOURCE_GOVERNOR", "SQLSERVER_AUDIT", "SQLSERVER_BACKUP_RESTORE"]
    sqlserver-dev-se = ["MSDTC", "RESOURCE_GOVERNOR", "SQLSERVER_AUDIT", "SQLSERVER_BACKUP_RESTORE"]
    db2-ae           = ["DB2_AUDIT"]
    db2-se           = ["DB2_AUDIT"]
    db2-ce           = ["DB2_AUDIT"]
  }, var.engine, [])

  option_ports = { MSDTC = 5000, OEM = 5500, SSAS = 2383, SSL = 2484, SSRS = 8443 }

  option_settings_needed = {
    DB2_AUDIT                = ["IAM_ROLE_ARN", "S3_BUCKET_ARN"]
    EFS_INTEGRATION          = ["EFS_ID", "USE_IAM_ROLE"]
    MSDTC                    = ["AUTHENTICATION"]
    SQLSERVER_BACKUP_RESTORE = ["IAM_ROLE_ARN"]
    SSRS                     = ["MAX_MEMORY"]
    Timezone                 = ["TIME_ZONE"]
  }

  option_defaults = {
    NATIVE_NETWORK_ENCRYPTION = {
      "SQLNET.CRYPTO_CHECKSUM_SERVER"       = "REQUIRED"
      "SQLNET.CRYPTO_CHECKSUM_TYPES_SERVER" = "SHA256,SHA384,SHA512"
      "SQLNET.ENCRYPTION_SERVER"            = "REQUIRED"
      "SQLNET.ENCRYPTION_TYPES_SERVER"      = "AES256,AES192"
    }
    MSDTC = { TRANSACTION_LOG_SIZE = "4" }
    SSL   = { "SQLNET.SSL_VERSION" = "1.2" }
  }

  audit_option = local.audit_on ? {
    MARIADB_AUDIT_PLUGIN = {
      version = null
      port    = null
      settings = merge(
        { SERVER_AUDIT_EVENTS = join(",", sort(var.logs.audit_events)) },
        length(var.logs.audit_excluded_users) > 0 ? { SERVER_AUDIT_EXCL_USERS = join(",", sort(var.logs.audit_excluded_users)) } : {},
      )
    }
  } : {}

  options = merge(
    local.audit_option,
    local.family == "oracle" && !contains(keys(var.options), "SSL") ? { NATIVE_NETWORK_ENCRYPTION = { version = null, port = null, settings = local.option_defaults.NATIVE_NETWORK_ENCRYPTION } } : {},
    { for name, option in var.options : name => {
      version  = option.version != null ? option.version : name == "S3_INTEGRATION" ? "1.0" : null
      port     = option.port != null ? option.port : lookup(local.option_ports, name, null)
      settings = merge(lookup(local.option_defaults, name, {}), option.settings)
    } },
  )

  source_has_options = var.replica_of != null && contains(["oracle", "sqlserver"], local.family)
  own_option_group   = var.engine != "postgres" && !local.source_has_options
  option_group_name  = one(aws_db_option_group.this[*].name)

  role_features = {
    postgres  = ["Lambda", "s3Export", "s3Import"]
    mysql     = []
    mariadb   = []
    oracle    = ["EFS_INTEGRATION", "S3_INTEGRATION"]
    sqlserver = ["S3_INTEGRATION"]
    db2       = ["S3_INTEGRATION"]
  }[local.family]

  oracle_character_sets = [
    "AL32UTF8", "AR8ISO8859P6", "AR8MSWIN1256", "BLT8ISO8859P13", "BLT8MSWIN1257", "CL8ISO8859P5", "CL8MSWIN1251", "EE8ISO8859P2", "EE8MSWIN1250", "EL8ISO8859P7", "EL8MSWIN1253",
    "IW8ISO8859P8", "IW8MSWIN1255", "JA16EUC", "JA16EUCTILDE", "JA16SJIS", "JA16SJISTILDE", "KO16MSWIN949", "NE8ISO8859P10", "NEE8ISO8859P4", "TH8TISASCII", "TR8MSWIN1254",
    "US7ASCII", "UTF8", "VN8MSWIN1258", "WE8ISO8859P1", "WE8ISO8859P15", "WE8ISO8859P9", "WE8MSWIN1252", "ZHS16GBK", "ZHT16HKSCS", "ZHT16MSWIN950", "ZHT32EUC",
  ]
  multi_tenant     = try(var.oracle.multi_tenant, false)
  tenant_databases = var.oracle == null ? {} : var.oracle.tenant_databases
  character_set    = try(coalesce(try(var.oracle.character_set, null), try(var.sql_server.collation, null)), null)
  nchar_set        = try(var.oracle.national_character_set, null)
  time_zone        = try(coalesce(try(var.sql_server.time_zone, null), try(var.db2.time_zone, null)), null)
  db2_tls_port     = try(var.db2.tls_port, 50443)
  tls_port         = local.family == "db2" ? local.db2_tls_port : local.family == "oracle" ? try(local.options["SSL"].port, null) : local.port

  log_parameters = merge(
    contains(local.log_types, "general") ? { general_log = "1" } : {},
    contains(local.log_types, "slowquery") ? { slow_query_log = "1" } : {},
    length(setintersection(local.log_types, ["general", "slowquery"])) > 0 ? { log_output = "FILE" } : {},
  )

  integration_parameters = {
    mysql = {
      binlog_format    = "ROW"
      binlog_row_image = "full"
    }
    postgres = {
      "rds.logical_replication"   = "1"
      "rds.replica_identity_full" = "1"
      max_replication_slots       = "20"
      max_wal_senders             = "20"
      session_replication_role    = "origin"
      wal_sender_timeout          = "60000"
    }
    mariadb   = {}
    oracle    = {}
    sqlserver = {}
    db2       = {}
  }

  fixed_parameters = {
    mysql     = { require_secure_transport = "1" }
    mariadb   = { require_secure_transport = "1" }
    postgres  = { "rds.force_ssl" = "1" }
    oracle    = {}
    sqlserver = { "rds.force_ssl" = "1" }
    db2 = merge(
      { db2comm = "SSL", ssl_svcename = tostring(local.db2_tls_port) },
      try(var.db2.customer_id, null) == null ? {} : { "rds.ibm_customer_id" = var.db2.customer_id, "rds.ibm_site_id" = var.db2.site_id },
    )
  }[local.family]

  parameters = merge(
    local.log_parameters,
    length(var.integrations) > 0 ? local.integration_parameters[local.family] : {},
    var.parameters,
    local.fixed_parameters,
  )

  parameters_without_restart = [
    "checkpoint_timeout", "default_statistics_target", "effective_cache_size", "general_log", "idle_in_transaction_session_timeout",
    "innodb_lock_wait_timeout", "innodb_print_all_deadlocks", "interactive_timeout", "lock_timeout", "log_autovacuum_min_duration",
    "log_connections", "log_disconnections", "log_lock_waits", "log_min_duration_statement", "log_output", "log_statement",
    "log_temp_files", "long_query_time", "maintenance_work_mem", "max_allowed_packet", "max_wal_size", "random_page_cost",
    "rds.force_ssl", "rds.ibm_customer_id", "rds.ibm_site_id", "require_secure_transport", "slow_query_log", "statement_timeout", "wait_timeout", "work_mem",
  ]
  parameters_now = [
    for name in keys(local.parameters) : name if local.family == "sqlserver" ? !startswith(name, "rds.") && !contains(try(var.sql_server.restart_parameters, []), name) : contains(local.parameters_without_restart, name)
  ]

  weekdays = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]

  backup_minutes = try([for minutes in [[for part in split("-", var.backup_window) : tonumber(substr(part, 0, 2)) * 60 + tonumber(substr(part, 3, 2))]] : {
    start  = minutes[0]
    length = (minutes[1] - minutes[0] + 1440) % 1440
  }][0], null)

  maintenance_minutes = try([for minutes in [[for part in split("-", var.maintenance_window) : index(local.weekdays, substr(part, 0, 3)) * 1440 + tonumber(substr(part, 4, 2)) * 60 + tonumber(substr(part, 7, 2))]] : {
    start  = minutes[0]
    length = (minutes[1] - minutes[0] + 10080) % 10080
  }][0], null)

  windows_overlap = local.backup_minutes == null || local.maintenance_minutes == null ? false : anytrue([
    for day in range(-1, 14) : day * 1440 + local.backup_minutes.start < local.maintenance_minutes.start + local.maintenance_minutes.length && local.maintenance_minutes.start < day * 1440 + local.backup_minutes.start + local.backup_minutes.length
  ])

  resource_ids = concat([aws_db_instance.this.resource_id], [for replica in values(aws_db_instance.replica) : replica.resource_id])

  connect_policy_json = !coalesce(local.iam_login, false) || length(var.iam_users) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ConnectToDatabase"
      Effect   = "Allow"
      Action   = "rds-db:connect"
      Resource = flatten([for id in local.resource_ids : [for user in sort(var.iam_users) : "arn:${local.partition}:rds-db:${local.region}:${local.account_id}:dbuser:${id}/${user}"]])
    }]
  })

  alert_categories = {
    availability         = "availability"
    backup               = "backup"
    configuration_change = "configuration change"
    deletion             = "deletion"
    failover             = "failover"
    failure              = "failure"
    low_storage          = "low storage"
    maintenance          = "maintenance"
    notification         = "notification"
    read_replica         = "read replica"
    recovery             = "recovery"
  }

  metric_alarms = {
    connections = {
      metric  = "DatabaseConnections"
      default = null
      text    = "connections are open. Look for an app that does not close them${local.proxy_possible ? ", or use the input proxy" : ""}."
    }
    cpu = {
      metric  = "CPUUtilization"
      default = 90
      text    = "percent CPU for 15 minutes. Look at the top queries in Database Insights, or use a larger instance_class."
    }
    free_storage = {
      metric    = "FreeStorageSpace"
      statistic = "Minimum"
      operator  = "LessThanThreshold"
      default   = floor(var.storage.size_gb * 1073741824 / 10)
      text      = "bytes are free. A full disk stops the database. Delete data, or raise storage.size_gb or max_size_gb."
    }
    log_storage = {
      metric    = "FreeStorageSpaceLogVolume"
      statistic = "Minimum"
      operator  = "LessThanThreshold"
      default   = floor(1024 * 1073741824 / 10)
      text      = "bytes are free on the disk of the transaction log. A full one stops the database. Look for replicas that are behind and for old replication slots."
    }
    memory = {
      metric   = "FreeableMemory"
      operator = "LessThanThreshold"
      default  = null
      text     = "bytes of memory are free. Look at the number of connections and the memory settings, or use a larger instance_class."
    }
    read_latency = {
      metric    = "ReadLatency"
      statistic = "p90"
      default   = 0.02
      text      = "seconds for a read from the disk. Look for missing indexes, or give the disk more IOPS."
    }
    replica_lag = {
      metric    = "ReplicaLag"
      statistic = "Maximum"
      default   = 600
      text      = "seconds behind its source. Look for long queries on the replica and heavy writes on the source, or use a larger instance_class."
    }
    surplus_credits = {
      metric    = "CPUSurplusCreditsCharged"
      statistic = "Maximum"
      default   = 0
      text      = "extra CPU credits, which cost money. The db.t instance is too small for this load: use db.m or db.r."
    }
    transaction_ids = {
      metric    = "MaximumUsedTransactionIDs"
      statistic = "Maximum"
      default   = 1000000000
      text      = "used transaction IDs. At about 2 billion PostgreSQL stops all writes. Look for long transactions, old replication slots and a vacuum that does not finish."
    }
    write_latency = {
      metric    = "WriteLatency"
      statistic = "p90"
      default   = 0.02
      text      = "seconds for a write to the disk. Give the disk more IOPS, or write in larger steps."
    }
  }

  thresholds = merge({ for key, alarm in local.metric_alarms : key => alarm.default if alarm.default != null }, var.alarms.thresholds)

  alarm_targets = merge(
    { "" = { name = local.instance_name, class = var.instance_class, replica = var.replica_of != null } },
    { for label, replica in var.replicas : "${label}_" => { name = local.replica_names[label], class = coalesce(replica.instance_class, var.instance_class), replica = true } },
  )

  alarms = merge([
    for prefix, target in local.alarm_targets : {
      for key, threshold in local.thresholds : "${prefix}${key}" => {
        description         = "Database ${target.name}: ${lookup(local.metric_alarms[key], "operator", "GreaterThanThreshold") == "LessThanThreshold" ? "less" : "more"} than ${threshold} ${local.metric_alarms[key].text}"
        comparison_operator = lookup(local.metric_alarms[key], "operator", "GreaterThanThreshold")
        threshold           = threshold
        namespace           = "AWS/RDS"
        metric_name         = local.metric_alarms[key].metric
        dimensions          = { DBInstanceIdentifier = target.name }
        statistic           = startswith(lookup(local.metric_alarms[key], "statistic", "Average"), "p") ? null : lookup(local.metric_alarms[key], "statistic", "Average")
        extended_statistic  = startswith(lookup(local.metric_alarms[key], "statistic", "Average"), "p") ? lookup(local.metric_alarms[key], "statistic", "Average") : null
        period              = 300
        evaluation_periods  = 3
        datapoints_to_alarm = 3
        treat_missing_data  = "missing"
      }
      if var.alarms.create && !contains(var.alarms.disabled, key) && !contains(var.alarms.disabled, "${prefix}${key}") && lookup({
        log_storage     = var.storage.dedicated_log_volume
        replica_lag     = target.replica && local.family != "db2"
        surplus_credits = startswith(target.class, "db.t")
        transaction_ids = var.engine == "postgres"
      }, key, true)
    }
  ]...)
}
