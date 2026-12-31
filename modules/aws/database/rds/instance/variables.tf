variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. Cannot change for a running database, see the README."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. Cannot change for a running database."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. Cannot change for a running database."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "The name <application>-<environment>-<name> must be at most 100 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "instance_name" {
  description = "Own name of the database instance, for when <application>-<environment>-<name> is longer than the 63 characters that AWS allows, or to keep the name of an older database. It is part of the address. Cannot change for a running database: rename it with the AWS CLI first, see the README. A second database needs another name, not only another instance_name, because roles, alarms and alerts are named after name."
  type        = string
  default     = null

  validation {
    condition     = length(coalesce(var.instance_name, "${var.application}-${var.environment}-${var.name}")) <= 63
    error_message = "The instance name \"${coalesce(var.instance_name, "${var.application}-${var.environment}-${var.name}")}\" has ${length(coalesce(var.instance_name, "${var.application}-${var.environment}-${var.name}"))} characters. AWS allows at most 63. Set instance_name to a shorter name."
  }

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", coalesce(var.instance_name, "${var.application}-${var.environment}-${var.name}")))
    error_message = "The instance name \"${coalesce(var.instance_name, "${var.application}-${var.environment}-${var.name}")}\" must start with a lowercase letter and have only lowercase letters, digits and single -, not at the end. Change application and name, or set instance_name."
  }
}

variable "tags" {
  description = "Additional tags of all resources, also copied to the backups. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries, because AWS allows 50 and the module adds 4. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:") && !startswith(lower(key), "rds:")])
    error_message = "tags must not use keys that start with aws: or rds:. Got ${join(", ", keys(var.tags))}."
  }
}

variable "engine" {
  description = "Database engine: postgres, mysql, mariadb, oracle-ee, oracle-ee-cdb, oracle-se2, oracle-se2-cdb, sqlserver-ee, sqlserver-se, sqlserver-web, sqlserver-ex, sqlserver-dev-ee, sqlserver-dev-se, db2-ae, db2-se or db2-ce. The README has a table. Can never change here. For a replica or a restore, write the engine of the source."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["postgres", "mysql", "mariadb", "oracle-ee", "oracle-ee-cdb", "oracle-se2", "oracle-se2-cdb", "sqlserver-ee", "sqlserver-se", "sqlserver-web", "sqlserver-ex", "sqlserver-dev-ee", "sqlserver-dev-se", "db2-ae", "db2-se", "db2-ce"], var.engine)
    error_message = "engine must be postgres, mysql, mariadb, oracle-ee, oracle-ee-cdb, oracle-se2, oracle-se2-cdb, sqlserver-ee, sqlserver-se, sqlserver-web, sqlserver-ex, sqlserver-dev-ee, sqlserver-dev-se, db2-ae, db2-se or db2-ce. Got \"${var.engine}\"."
  }
}

variable "engine_version" {
  description = "Major version, such as 18 for postgres, 8.4 for mysql, 11.8 for mariadb, 19 for Oracle, 16.00 for SQL Server and 12.1 for Db2. AWS then picks the minor version and keeps it up to date. A full version such as 17.7 needs updates.auto_minor = false. SQL Server with your own media needs the full name of your engine version. Versions at the end of their support are refused. A higher major version is an upgrade, see updates."
  type        = string
  nullable    = false

  validation {
    condition = can(regex({
      postgres  = "^[0-9]+(\\.[0-9]+)?$"
      mysql     = "^[0-9]+\\.[0-9]+(\\.[0-9]+)?$"
      mariadb   = "^[0-9]+\\.[0-9]+(\\.[0-9]+)?$"
      oracle    = "^[0-9]+(\\.0\\.0\\.0\\.ru-[0-9]{4}-[0-9]{2}\\.(rur-[0-9]{4}-[0-9]{2}|spb-[0-9]+)\\.r[0-9]+)?$"
      sqlserver = "^[0-9]+\\.00(\\.[0-9]+\\.[0-9]+\\.[A-Za-z0-9][A-Za-z0-9._-]*)?$"
      db2       = "^[0-9]+\\.[0-9]+(\\.[0-9]+\\.[0-9]+\\.sb[0-9]+\\.r[0-9]+)?$"
    }[split("-", var.engine)[0]], var.engine_version))
    error_message = "engine_version must look like 17 or 17.7 for postgres, 8.4 or 8.4.13 for mysql, 11.8 or 11.8.5 for mariadb, 19 or 19.0.0.0.ru-2026-07.rur-2026-07.r1 for Oracle, 16.00 or 16.00.4325.4.v1 for SQL Server, and 12.1 or 12.1.4.0.sb00080714.r1 for Db2. Got \"${var.engine_version}\" for ${var.engine}."
  }

  validation {
    condition = try({
      postgres  = try(tonumber(split(".", var.engine_version)[0]) >= 15, true)
      mysql     = try(contains(["8.4"], join(".", slice(split(".", var.engine_version), 0, 2))) || tonumber(split(".", var.engine_version)[0]) * 1000 + tonumber(split(".", var.engine_version)[1]) >= 9007, true)
      mariadb   = try(contains(["10.11", "11.4", "11.8"], join(".", slice(split(".", var.engine_version), 0, 2))) || tonumber(split(".", var.engine_version)[0]) * 1000 + tonumber(split(".", var.engine_version)[1]) >= 12003, true)
      oracle    = try(startswith("${var.engine_version}.", "19.") || var.engine == "oracle-ee-cdb" && tonumber(split(".", var.engine_version)[0]) >= 26, true)
      sqlserver = try(tonumber(split(".", var.engine_version)[0]) >= (var.engine == "sqlserver-dev-se" ? 17 : 15) && (var.engine != "sqlserver-web" || tonumber(split(".", var.engine_version)[0]) <= 16), true)
      db2       = try(tonumber(split(".", var.engine_version)[0]) * 1000 + tonumber(split(".", var.engine_version)[1]) >= 12001, true)
    }[split("-", var.engine)[0]], true)
    error_message = "engine_version must be 15 or higher for postgres; 8.4, 9.7 or higher for mysql; 10.11, 11.4, 11.8, 12.3 or higher for mariadb; 19 for Oracle, or 26 with oracle-ee-cdb; 15.00, 16.00 or 17.00 for SQL Server (web only to 16.00, dev-se only 17.00); 12.1 for Db2. Others do not exist or end within months. Got \"${var.engine_version}\" for ${var.engine}."
  }
}

variable "license_model" {
  description = "Who brings the license, for Oracle, SQL Server and Db2. Required where you have a choice: oracle-se2 and oracle-se2-cdb (license-included or bring-your-own-license), sqlserver-ee and sqlserver-se (license-included or bring-your-own-media), db2-ae and db2-se (bring-your-own-license or marketplace-license). The other engines have only one, see the README. Not with replica_of, which has the one of its source."
  type        = string
  default     = null

  validation {
    condition     = var.license_model == null || contains(local.license_models, coalesce(var.license_model, "none"))
    error_message = "license_model ${length(local.license_models) == 0 ? "is only for Oracle, SQL Server and Db2" : "must be ${join(" or ", local.license_models)} for ${var.engine}"}. Got \"${coalesce(var.license_model, "null")}\"."
  }

  validation {
    condition     = var.replica_of == null ? var.license_model != null || length(local.license_models) < 2 : var.license_model == null
    error_message = "license_model ${var.replica_of == null ? "is required for ${var.engine}: ${join(" or ", local.license_models)}. It decides what you pay" : "cannot be used with replica_of, because a replica has the one of its source"}."
  }

  validation {
    condition     = !startswith(var.engine, "sqlserver-dev-") && coalesce(var.license_model, "none") != "bring-your-own-media" || can(regex("^[0-9]+\\.00\\.[0-9]+\\.[0-9]+\\..+$", var.engine_version))
    error_message = "${var.engine} with your own media runs only an engine version that you made from your files. Write its full name in engine_version, such as 17.00.4075.5.my-version. The README says how to make it. Got \"${var.engine_version}\"."
  }
}

variable "instance_class" {
  description = "Size of the database. Start with db.t4g.micro, the smallest ARM size, and take a larger one, such as db.m8g.large or db.r8g.large, when the load needs it. Oracle, SQL Server and Db2 run only on Intel and AMD, such as db.r7i.large or db.t3.medium. A change stops the database for some minutes, in the maintenance window by default."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^db\\.[a-z][a-z0-9]*\\.(micro|small|medium|large|xlarge|[0-9]+xlarge|metal(-[0-9]+xl)?)(\\.tpc[12]\\.mem[0-9]x)?$", var.instance_class))
    error_message = "instance_class must look like db.r8g.large. Got \"${var.instance_class}\"."
  }

  validation {
    condition     = !can(regex("^db\\.(t1|t2|m1|m2|m3|m4|r3|r4|x1|x1e)\\.", var.instance_class))
    error_message = "instance_class \"${var.instance_class}\" is of an old generation that AWS ends. Use a newer one, such as db.t4g, db.m8g or db.r8g."
  }

  validation {
    condition     = local.open_source || !can(regex("^db\\.[a-z]+[0-9]+g", var.instance_class))
    error_message = "instance_class \"${var.instance_class}\" has a Graviton processor, and ${var.engine} runs only on Intel and AMD. Use db.t3, db.m7i or db.r7i."
  }

  validation {
    condition     = var.engine != "db2-ce" || contains(["db.t3.small", "db.t3.medium", "db.t3.large", "db.m6i.large", "db.m7i.large"], var.instance_class)
    error_message = "instance_class for db2-ce, the free edition, must be db.t3.small, db.t3.medium, db.t3.large, db.m6i.large or db.m7i.large. Got \"${var.instance_class}\"."
  }
}

variable "database_name" {
  description = "Name of a first database that AWS makes. Letters, digits and _, starting with a letter. By default MySQL, MariaDB and Db2 have none, PostgreSQL has only postgres, and Oracle has ORCL. For Oracle it is the SID, at most 8 letters and digits, or the name of the first tenant database of a -cdb engine. For Db2 at most 8. Not for SQL Server: make databases with SQL. Only for a new database: it can never change. Not with restore and replica_of."
  type        = string
  default     = null

  validation {
    condition = var.database_name == null || can(regex({
      postgres  = "^[A-Za-z][A-Za-z0-9_]{0,62}$"
      mysql     = "^[A-Za-z][A-Za-z0-9_]{0,63}$"
      mariadb   = "^[A-Za-z][A-Za-z0-9_]{0,63}$"
      oracle    = "^[A-Za-z][A-Za-z0-9]{0,7}$"
      sqlserver = "^$"
      db2       = "^[A-Za-z][A-Za-z0-9_]{0,7}$"
    }[local.family], var.database_name))
    error_message = "database_name must start with a letter and have only letters, digits and _, at most 64 characters, 63 for postgres. For Oracle and Db2 it has at most 8. SQL Server takes none. Got \"${coalesce(var.database_name, "null")}\" for ${var.engine}."
  }

  validation {
    condition     = local.family != "oracle" || !contains(["NULL", "RDSCDB"], upper(coalesce(var.database_name, "none")))
    error_message = "database_name cannot be NULL or RDSCDB for Oracle, because these words are taken. Got \"${coalesce(var.database_name, "null")}\"."
  }

  validation {
    condition     = var.database_name == null || var.restore == null && var.replica_of == null
    error_message = "database_name cannot be used with restore or replica_of, because the databases come from the source."
  }
}

variable "master_user" {
  description = "Main user of the database: name (1 to 16 letters, digits and _, can never change), secret_arn (a secret of yours in Secrets Manager that already has a value: the password alone, or JSON with the key password), secret_version_id (default: the current value), password_version (raise it to send a new password). The password never gets into the state. Required for a new database, optional with restore, not allowed with replica_of, and with restore not for oracle.multi_tenant."
  type = object({
    name              = string
    secret_arn        = string
    secret_version_id = optional(string, null)
    password_version  = optional(number, 1)
  })
  default = null

  validation {
    condition     = var.replica_of == null ? var.master_user != null || var.restore != null : var.master_user == null
    error_message = "master_user is ${var.master_user == null ? "missing. A new database needs it" : "set together with replica_of. A replica has the users of its source: remove master_user"}."
  }

  validation {
    condition     = var.master_user == null || var.restore == null || !try(var.oracle.multi_tenant, false)
    error_message = "master_user cannot be used with restore and oracle.multi_tenant, because AWS refuses a password for the whole database there. Leave it out: the users come with the backup."
  }

  validation {
    condition     = var.master_user == null ? true : can(regex("^[A-Za-z][A-Za-z0-9_]{0,15}$", var.master_user.name))
    error_message = "master_user.name must be 1 to 16 letters, digits and _, starting with a letter. Got \"${try(coalesce(var.master_user.name, "null"), "null")}\"."
  }

  validation {
    condition     = var.master_user == null ? true : !contains(["rdsadmin", "rdsdb", "sa", "sys", "system"], try(lower(var.master_user.name), ""))
    error_message = "master_user.name cannot be rdsadmin, rdsdb, sa, sys or system: these users belong to AWS or the engine."
  }

  validation {
    condition     = var.master_user == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", var.master_user.secret_arn))
    error_message = "master_user.secret_arn must be the ARN of a secret in Secrets Manager. Got \"${try(coalesce(var.master_user.secret_arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.master_user == null ? true : try(var.master_user.secret_version_id == null || length(var.master_user.secret_version_id) >= 32 && length(var.master_user.secret_version_id) <= 64, false)
    error_message = "master_user.secret_version_id must be the ID of a version of the secret, 32 to 64 characters. Got \"${try(coalesce(var.master_user.secret_version_id, "null"), "null")}\"."
  }

  validation {
    condition     = var.master_user == null ? true : try(var.master_user.password_version >= 1 && floor(var.master_user.password_version) == var.master_user.password_version, false)
    error_message = "master_user.password_version must be a whole number from 1. Got ${try(coalesce(var.master_user.password_version, "null"), "null")}."
  }
}

variable "restore" {
  description = "Fills a new database from a backup. Exactly one of snapshot_id (name or ARN of a snapshot), source_instance (name of a database in this account and Region), source_resource_id (its ID db-..., also when it is deleted) and automated_backup_arn (also a copy from another Region, output backup_copy_arn). time (UTC, such as 2026-12-24T10:00:00Z) is for the last three, default the newest. Users, databases and the KMS key come from the backup. Only for a new database: later changes are ignored."
  type = object({
    snapshot_id          = optional(string, null)
    source_instance      = optional(string, null)
    source_resource_id   = optional(string, null)
    automated_backup_arn = optional(string, null)
    time                 = optional(string, null)
  })
  default = null

  validation {
    condition     = var.restore == null ? true : length([for source in [var.restore.snapshot_id, var.restore.source_instance, var.restore.source_resource_id, var.restore.automated_backup_arn] : source if source != null]) == 1
    error_message = "restore needs exactly one of snapshot_id, source_instance, source_resource_id and automated_backup_arn. Got ${jsonencode(var.restore)}."
  }

  validation {
    condition     = var.restore == null ? true : var.restore.time == null || var.restore.snapshot_id == null && can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$", var.restore.time)) && can(formatdate("YYYY", var.restore.time))
    error_message = "restore.time must be a time in UTC such as 2026-12-24T10:00:00Z, and not with snapshot_id. Got \"${try(coalesce(var.restore.time, "null"), "null")}\"."
  }

  validation {
    condition = var.restore == null ? true : alltrue([
      var.restore.source_resource_id == null || can(regex("^db-[A-Z0-9]+$", var.restore.source_resource_id)),
      var.restore.automated_backup_arn == null || can(regex("^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:auto-backup:[a-z0-9-]+$", var.restore.automated_backup_arn)),
      var.restore.source_instance == null || can(regex("^[a-z][a-z0-9-]{0,62}$", var.restore.source_instance)),
      var.restore.snapshot_id == null || can(regex("^(arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:snapshot:)?((rds|awsbackup|rds-final):)?[A-Za-z][A-Za-z0-9:-]{0,254}$", var.restore.snapshot_id)),
    ])
    error_message = "restore has a value with a wrong form: snapshot_id is a name or ARN, source_instance a name, source_resource_id looks like db-ABC123, automated_backup_arn like arn:aws:rds:<region>:<account>:auto-backup:ab-123. Got ${jsonencode(var.restore)}."
  }

  validation {
    condition     = var.restore == null || var.replica_of == null
    error_message = "restore and replica_of cannot be used together: a replica gets its data from its source."
  }
}

variable "replica_of" {
  description = "Makes this database a read replica of another one, mostly of a database in another Region. arn: the source. replica_mode: only and required for Oracle and Db2, open-read-only (you can read from it) or mounted (only a standby, needs a smaller license). For replicas in the same Region use replicas. It takes no master_user, database_name, license_model or restore. Give storage at least the size of the source. Removing it makes an own database out of the replica: then set master_user with the name of the main user of the source, and license_model."
  type = object({
    arn          = string
    replica_mode = optional(string, null)
  })
  default = null

  validation {
    condition     = var.replica_of == null ? true : can(regex("^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:db:[a-z][a-z0-9-]*$", var.replica_of.arn))
    error_message = "replica_of.arn must be the ARN of a database instance. Got \"${try(coalesce(var.replica_of.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.replica_of == null || local.replicas_possible
    error_message = "replica_of does not work with ${var.engine}. AWS has replicas for postgres, mysql, mariadb, oracle-ee, oracle-ee-cdb, sqlserver-ee and Db2."
  }

  validation {
    condition     = var.replica_of == null ? true : local.has_replica_mode ? contains(["open-read-only", "mounted"], coalesce(var.replica_of.replica_mode, "none")) : var.replica_of.replica_mode == null
    error_message = "replica_of.replica_mode must be open-read-only or mounted for Oracle and Db2, because it decides which license you need, and is not for other engines. Got \"${try(coalesce(var.replica_of.replica_mode, "null"), "null")}\" for ${var.engine}."
  }
}

variable "subnet_ids" {
  description = "Private subnets for the database, in at least two zones of one VPC. With public_access, all must be public. The VPC of a running database cannot change here."
  type        = list(string)
  nullable    = false

  validation {
    condition     = alltrue([for subnet in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))])
    error_message = "subnet_ids must be subnet IDs. Got ${jsonencode(var.subnet_ids)}."
  }

  validation {
    condition     = length(var.subnet_ids) >= 2 && length(var.subnet_ids) <= 20 && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids needs 2 to 20 different subnets, in at least two zones. AWS wants that also for a database in one zone. Got ${length(var.subnet_ids)}: ${jsonencode(var.subnet_ids)}."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the database and its replicas. They must allow the port from the apps. The module opens nothing itself."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) >= 1 && alltrue([for group in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", group))])
    error_message = "security_group_ids needs at least one security group ID. Without one, AWS takes the default group of the VPC. Got ${jsonencode(var.security_group_ids)}."
  }

  validation {
    condition     = length(distinct(var.security_group_ids)) == length(var.security_group_ids)
    error_message = "security_group_ids must not name a group twice. Got ${jsonencode(var.security_group_ids)}."
  }
}

variable "port" {
  description = "Port of the database, 1150 to 65535. By default 5432 for postgres, 3306 for mysql and mariadb, 1521 for Oracle, 1433 for SQL Server and 50000 for Db2. A change restarts the database at once."
  type        = number
  default     = null

  validation {
    condition     = var.port == null ? true : var.port >= 1150 && var.port <= 65535 && floor(var.port) == var.port
    error_message = "port must be a whole number from 1150 to 65535. Got ${coalesce(var.port, 0)}."
  }

  validation {
    condition     = local.family != "sqlserver" || var.port == null ? true : !contains([1234, 1434, 3260, 3343, 3389, 47001, 49152, 49153, 49154, 49155, 49156], var.port)
    error_message = "port cannot be 1234, 1434, 3260, 3343, 3389, 47001 or 49152 to 49156 for SQL Server, because AWS uses them. Got ${coalesce(var.port, 0)}."
  }
}

variable "public_access" {
  description = "Gives the database and its replicas a public IP address. Off by default. Then it can be reached from the internet, as far as your security groups allow it. All subnets must be public. Never allow 0.0.0.0/0 there."
  type        = bool
  default     = false
  nullable    = false
}

variable "multi_az" {
  description = "true keeps a second copy in another zone, which takes over when the first one fails. It costs as much as the first one and serves no reads. Off by default: when the only copy or its zone fails, the database is down until AWS has it back or you restore it. Not for sqlserver-ex and sqlserver-dev-se, and for sqlserver-web only with 16.00."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.multi_az || !contains(["sqlserver-ex", "sqlserver-dev-se"], var.engine) && (var.engine != "sqlserver-web" || startswith(var.engine_version, "16."))
    error_message = "multi_az must be false for ${var.engine} ${var.engine_version}: AWS has it for SQL Server only with the editions ee, se and dev-ee, and with web on version 16.00."
  }

  validation {
    condition     = !var.multi_az || local.family != "sqlserver" || var.backup_retention_days > 0 && var.replica_of == null
    error_message = "multi_az of SQL Server needs backup_retention_days of at least 1, and does not work for a replica. Set multi_az = false."
  }
}

variable "availability_zone" {
  description = "Zone of the database, such as us-east-1a, only with multi_az = false. By default AWS picks one. Can never change."
  type        = string
  default     = null

  validation {
    condition     = var.availability_zone == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+[a-z]$", var.availability_zone))
    error_message = "availability_zone must look like us-east-1a. Got \"${coalesce(var.availability_zone, "null")}\"."
  }

  validation {
    condition     = var.availability_zone == null || !var.multi_az
    error_message = "availability_zone works only with multi_az = false, because a database in two zones can move between them."
  }
}

variable "storage" {
  description = "Disk of the database and its replicas. size_gb: 20 to 65536, can only grow. max_size_gb: AWS grows the disk by itself up to here, default twice the size, 0 never. type: gp3 (default), io2 or io1 for much and steady load, from 100 GB. iops: required for io2 and io1; for gp3 only from 400 GB (Oracle 200 GB, SQL Server any size), 12000 to 64000. throughput (MiB/s): only gp3 from the same size, 500 to 4000. SQL Server has other limits, see the README. dedicated_log_volume: own disk of 1000 GB for the transaction log, only io2 and io1 of postgres, mysql and mariadb, costs extra."
  type = object({
    size_gb              = optional(number, 20)
    max_size_gb          = optional(number, null)
    type                 = optional(string, "gp3")
    iops                 = optional(number, null)
    throughput           = optional(number, null)
    dedicated_log_volume = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["gp3", "io1", "io2"], var.storage.type)
    error_message = "storage.type must be gp3, io2 or io1. gp2 is the generation before gp3, and AWS has ended standard. Got \"${var.storage.type}\"."
  }

  validation {
    condition     = var.storage.size_gb >= (var.storage.type == "gp3" ? 20 : 100) && var.storage.size_gb <= (local.family == "sqlserver" && var.storage.type != "io2" ? 16384 : 65536) && floor(var.storage.size_gb) == var.storage.size_gb
    error_message = "storage.size_gb must be a whole number from 20 for gp3 and from 100 for io1 and io2, to 65536, and to 16384 for SQL Server with gp3 or io1. Got ${var.storage.size_gb} with ${var.storage.type}."
  }

  validation {
    condition     = var.storage.max_size_gb == null ? true : var.storage.max_size_gb == 0 || var.storage.max_size_gb >= var.storage.size_gb * 1.1 && var.storage.max_size_gb <= (local.family == "sqlserver" && var.storage.type != "io2" ? 16384 : 65536) && floor(var.storage.max_size_gb) == var.storage.max_size_gb
    error_message = "storage.max_size_gb must be 0 (never grow), or a whole number at least 10 percent above size_gb and at most 65536, or 16384 for SQL Server with gp3 or io1. Got ${coalesce(var.storage.max_size_gb, 0)} with size_gb ${var.storage.size_gb}."
  }

  validation {
    condition     = var.storage.type == "gp3" || var.storage.iops != null && var.storage.throughput == null
    error_message = "storage.iops is required for ${var.storage.type}, and storage.throughput is only for gp3. Got iops ${coalesce(var.storage.iops, 0)} and throughput ${coalesce(var.storage.throughput, 0)}."
  }

  validation {
    condition     = var.storage.type != "gp3" || var.storage.size_gb >= local.gp3_large_from || var.storage.iops == null && var.storage.throughput == null
    error_message = "storage.iops and storage.throughput work for gp3 with ${var.engine} only from ${local.gp3_large_from} GB. A smaller disk always has 3000 IOPS and 125 MiB/s. Got size_gb ${var.storage.size_gb}."
  }

  validation {
    condition     = var.storage.type != "gp3" || var.storage.iops == null ? true : var.storage.iops >= local.gp3_iops[0] && var.storage.iops <= min(local.gp3_iops[1], var.storage.size_gb * 500) && floor(var.storage.iops) == var.storage.iops
    error_message = "storage.iops must be a whole number from ${local.gp3_iops[0]} to ${local.gp3_iops[1]} for gp3 with ${var.engine}, and at most 500 for each GB. Got ${coalesce(var.storage.iops, 0)} for ${var.storage.size_gb} GB."
  }

  validation {
    condition     = var.storage.throughput == null ? true : var.storage.throughput >= max(local.gp3_throughput[0], local.mysql_like ? ceil(coalesce(var.storage.iops, local.gp3_iops[0]) / 64) : 0) && var.storage.throughput <= min(local.gp3_throughput[1], coalesce(var.storage.iops, local.gp3_iops[0]) * 0.25) && floor(var.storage.throughput) == var.storage.throughput
    error_message = "storage.throughput must be a whole number from ${local.gp3_throughput[0]} to ${local.gp3_throughput[1]} for ${var.engine}, at most a quarter of iops, and for mysql and mariadb above 32000 iops at least iops / 64. Got ${coalesce(var.storage.throughput, 0)} with ${coalesce(var.storage.iops, local.gp3_iops[0])} iops."
  }

  validation {
    condition = var.storage.type == "gp3" || var.storage.iops == null ? true : var.storage.iops >= 1000 && floor(var.storage.iops) == var.storage.iops && var.storage.iops <= var.storage.size_gb * (var.storage.type == "io1" ? 50 : 1000) && var.storage.iops <= (
      var.storage.type == "io2" ? (local.family == "oracle" && var.storage.size_gb < 200 ? 199000 : 256000) : local.family == "sqlserver" ? 64000 : var.storage.size_gb < local.gp3_large_from ? (local.family == "oracle" ? 9950 : 19950) : 256000
    )
    error_message = "storage.iops must be a whole number from 1000 to 256000, at most 1000 for each GB with io2 and 50 with io1. io1 takes less below ${local.gp3_large_from} GB, and at most 64000 for SQL Server. Got ${coalesce(var.storage.iops, 0)} for ${var.storage.size_gb} GB with ${var.storage.type}."
  }

  validation {
    condition     = var.storage.type == "gp3" && local.family != "sqlserver" || var.storage.type != "gp3" && var.storage.iops == null ? true : coalesce(var.storage.iops, 3000) >= (local.family == "sqlserver" && var.storage.type == "io1" ? 1 : 0.5) * max(var.storage.size_gb, coalesce(var.storage.max_size_gb, min(var.storage.size_gb * 2, local.family == "sqlserver" && var.storage.type != "io2" ? 16384 : 65536)))
    error_message = "storage.iops must be at least half of the largest size in GB, and as much as this size for SQL Server with io1. Got ${coalesce(var.storage.iops, 3000)} iops for up to ${max(var.storage.size_gb, coalesce(var.storage.max_size_gb, min(var.storage.size_gb * 2, local.family == "sqlserver" && var.storage.type != "io2" ? 16384 : 65536)))} GB. Raise iops, or set a lower max_size_gb."
  }

  validation {
    condition     = !var.storage.dedicated_log_volume || var.storage.type != "gp3" && local.open_source
    error_message = "storage.dedicated_log_volume works only with io2 and io1, and only with postgres, mysql and mariadb. Got ${var.storage.type} with ${var.engine}."
  }
}

variable "encryption" {
  description = "Encryption of the disk, backups, replicas, performance data and logs: customer_key uses kms_key_arn, aws_key uses the key of AWS for RDS. Always on. Can never change for a running database."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Required while encryption is customer_key. It must be symmetric and in the same account and Region. For a restore it must be the key of the source. Can never change for a running database."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an ID or alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "iam_login" {
  description = "Lets apps log in with their IAM role in place of a password, with postgres, mysql and mariadb. On by default, free. It does nothing for the other engines, which do not have it. Each database user needs one SQL command, see the README. Passwords keep working."
  type        = bool
  default     = true
  nullable    = false
}

variable "iam_users" {
  description = "Names of the database users that the output connect_policy_json allows, such as orders_app. The module does not make the users: do that with SQL. A policy for * is not possible on purpose."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for user in var.iam_users : can(regex("^[A-Za-z0-9_.@-]{1,63}$", user))])
    error_message = "iam_users must be names of database users with letters, digits and _ . @ -, without *. Got ${jsonencode(var.iam_users)}."
  }

  validation {
    condition     = length(var.iam_users) == 0 || var.iam_login && local.open_source
    error_message = "iam_users needs iam_login = true, and postgres, mysql or mariadb. ${var.engine} has ${local.open_source ? "it" : "no login with IAM"}."
  }
}

variable "parameters" {
  description = "Settings of the engine, as name => value in the units of AWS. Some change at once, all others wait for a restart, which you do yourself, see the README. The parameters that force TLS and that db2 fills are refused. With integrations, the parameters that they need are fixed. SQL Server: see sql_server.restart_parameters."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for name, value in var.parameters : can(regex(local.family == "sqlserver" ? "^[a-z0-9][a-z0-9 _.()%-]*$" : "^[a-z_][a-z0-9_.$-]*$", name)) && value != null])
    error_message = "parameters must have lowercase names, as AWS writes them, and values that are not null. Got ${jsonencode(var.parameters)}."
  }

  validation {
    condition     = length(setintersection(keys(var.parameters), ["rds.force_ssl", "require_secure_transport", "db2comm", "ssl_svcename", "rds.ibm_customer_id", "rds.ibm_site_id"])) == 0
    error_message = "parameters must not have rds.force_ssl, require_secure_transport, db2comm or ssl_svcename, because the module always forces TLS, and not rds.ibm_customer_id or rds.ibm_site_id, which db2 sets."
  }

  validation {
    condition = length(var.integrations) == 0 || alltrue([
      for name, value in local.integration_parameters[local.family] : lookup(var.parameters, name, value) == value || contains(["max_replication_slots", "max_wal_senders"], name) && try(tonumber(var.parameters[name]) >= 20, false)
    ])
    error_message = "parameters must not change what integrations need: ${jsonencode(local.integration_parameters[local.family])}. Only max_replication_slots and max_wal_senders may be higher. Got ${jsonencode(var.parameters)}."
  }
}

variable "options" {
  description = "More features of the engine, as option name => { version, port, settings }, for Oracle, SQL Server and Db2. The names and settings are those of AWS, the README has a table. port is for options with an own port, which your security groups must allow; it has the default of AWS. Oracle always gets NATIVE_NETWORK_ENCRYPTION with forced encryption, unless you give SSL; your settings win over the ones of the module. No passwords here. mysql and mariadb have only the audit log, see logs."
  type = map(object({
    version  = optional(string, null)
    port     = optional(number, null)
    settings = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(keys(var.options), local.option_choices)) == 0 && alltrue([for option in values(var.options) : option != null])
    error_message = "options ${length(local.option_choices) == 0 ? "does not work with ${var.engine}" : "takes ${join(", ", local.option_choices)} for ${var.engine}, not null"}. The README says why others are left out. Got ${join(", ", keys(var.options))}."
  }

  validation {
    condition     = length(var.options) == 0 || var.replica_of == null || local.family == "db2"
    error_message = "options cannot be used with replica_of for Oracle and SQL Server, because AWS gives such a replica an option group of its own."
  }

  validation {
    condition     = length(setintersection(keys(var.options), ["NATIVE_NETWORK_ENCRYPTION", "SSL"])) < 2
    error_message = "options cannot have NATIVE_NETWORK_ENCRYPTION and SSL together: Oracle works with only one of them."
  }

  validation {
    condition     = local.family != "oracle" || startswith("${var.engine_version}.", "19.") || !contains(keys(var.options), "OEM")
    error_message = "options cannot have OEM with Oracle ${var.engine_version}: Oracle removed it after 19."
  }

  validation {
    condition     = !startswith(var.engine, "oracle") || !contains(keys(var.options), "TDE") || startswith(var.engine, "oracle-ee")
    error_message = "options can have TDE only with Oracle Enterprise Edition. The disk is always encrypted, also without TDE. Got ${var.engine}."
  }

  validation {
    condition     = local.family != "sqlserver" || length(setintersection(keys(var.options), startswith(var.engine_version, "17.") ? ["SSAS", "SSIS", "SSRS"] : concat(startswith(var.engine_version, "16.") ? ["SSAS"] : [], var.engine == "sqlserver-se" || startswith(var.engine, "sqlserver-dev-") && startswith(var.engine_version, "15.") ? ["RESOURCE_GOVERNOR"] : []))) == 0
    error_message = "options: AWS has SSIS and SSRS for 15.00 and 16.00, SSAS only for 15.00, RESOURCE_GOVERNOR for Standard Edition only from 17.00 and for Developer Edition from 16.00. Got ${join(", ", keys(var.options))} with SQL Server ${var.engine_version}."
  }

  validation {
    condition     = length(setintersection(keys(var.options), ["SSAS", "SSIS", "SSRS"])) == 0 || var.domain != null && length(var.replicas) == 0
    error_message = "options SSAS, SSIS and SSRS need domain, because their users log in with Active Directory, and do not work with replicas. Got ${join(", ", keys(var.options))}."
  }

  validation {
    condition     = !contains(keys(var.options), "SSAS") || !var.multi_az
    error_message = "options SSAS needs multi_az = false."
  }

  validation {
    condition     = !contains(keys(var.options), "MSDTC") || contains(["1", "2"], lookup(var.parameters, "in-doubt xact resolution", "")) && (try(upper(var.options["MSDTC"].settings["AUTHENTICATION"]), "") != "MUTUAL" || var.domain != null)
    error_message = "options MSDTC needs the parameter \"in-doubt xact resolution\" = \"1\" (commit) or \"2\" (abort), and AUTHENTICATION = MUTUAL needs domain."
  }

  validation {
    condition     = var.license_model != "bring-your-own-media" || length(setintersection(keys(var.options), ["SSAS", "SSRS"])) == 0
    error_message = "options SSAS and SSRS do not work with license_model bring-your-own-media. Got ${join(", ", keys(var.options))}."
  }

  validation {
    condition = alltrue([
      for name, option in var.options : try(option.port, null) == null || contains(keys(local.option_ports), name) && try(option.port >= 1150 && option.port <= 49151 && floor(option.port) == option.port && option.port != local.port && (name != "SSAS" || option.port == 2383) && (local.family != "sqlserver" || !contains([1234, 1434, 3260, 3343, 3389, 47001], option.port)), false)
    ])
    error_message = "options[*].port is only for ${join(", ", keys(local.option_ports))}: a whole number from 1150 to 49151, not the port of the database (${local.port}) and not a port that AWS uses. SSAS has only 2383. Got ${jsonencode({ for name, option in var.options : name => try(option.port, null) })}."
  }

  validation {
    condition = alltrue([
      for name, needed in local.option_settings_needed : !contains(keys(var.options), name) || try(alltrue([for setting in needed : lookup(var.options[name].settings, setting, "") != ""]), false)
    ])
    error_message = "options needs these settings: ${join("; ", [for name, needed in local.option_settings_needed : "${name}: ${join(", ", needed)}"])}. Got ${jsonencode({ for name, option in var.options : name => try(keys(option.settings), []) })}."
  }

  validation {
    condition     = !contains(keys(var.options), "SQLSERVER_AUDIT") || try(lower(var.options["SQLSERVER_AUDIT"].settings["PUBLISH_TO_CLOUDWATCH"]) == "true", false) || try(length(var.options["SQLSERVER_AUDIT"].settings["IAM_ROLE_ARN"]) > 0 && length(var.options["SQLSERVER_AUDIT"].settings["S3_BUCKET_ARN"]) > 0, false)
    error_message = "options SQLSERVER_AUDIT needs a place for the audit files: the settings IAM_ROLE_ARN and S3_BUCKET_ARN, or PUBLISH_TO_CLOUDWATCH = \"true\"."
  }

  validation {
    condition = alltrue(flatten([
      for option in values(var.options) : [
        for setting, value in try(option.settings, {}) : value != null && !can(regex("(?i)password", setting)) && (!endswith(setting, "_ARN") || can(regex("^arn:aws[a-z-]*:", value)))
      ]
    ]))
    error_message = "options[*].settings must not be null, must not hold a password, because it would be in the state, and settings that end with _ARN must be ARNs. Got ${jsonencode({ for name, option in var.options : name => try(keys(option.settings), []) })}."
  }

  validation {
    condition     = !contains(keys(var.options), "SSL") || try(lookup(var.options["SSL"].settings, "SQLNET.SSL_VERSION", "1.2") == "1.2", true)
    error_message = "options SSL takes only 1.2 for SQLNET.SSL_VERSION, which is the default here. 1.0 is broken."
  }
}

variable "domain" {
  description = "Login with Microsoft Active Directory, not for mariadb. Either a directory of AWS Directory Service: directory_id (d-...) and role_arn (your role with the policy AmazonRDSDirectoryServiceAccess, which trusts directoryservice.rds.amazonaws.com and rds.amazonaws.com). Or your own directory, for Oracle, SQL Server and Db2: fqdn (corp.example.com), ou (the unit for the database), secret_arn (your secret with SELF_MANAGED_ACTIVE_DIRECTORY_USERNAME and _PASSWORD) and dns_ips (the two addresses of its DNS servers, twice the same one if you have only one)."
  type = object({
    directory_id = optional(string, null)
    role_arn     = optional(string, null)
    fqdn         = optional(string, null)
    ou           = optional(string, null)
    secret_arn   = optional(string, null)
    dns_ips      = optional(list(string), null)
  })
  default = null

  validation {
    condition = var.domain == null ? true : (
      var.domain.directory_id != null && var.domain.role_arn != null && length([for value in [var.domain.fqdn, var.domain.ou, var.domain.secret_arn, var.domain.dns_ips] : true if value != null]) == 0
      ||
      var.domain.directory_id == null && var.domain.role_arn == null && length([for value in [var.domain.fqdn, var.domain.ou, var.domain.secret_arn, var.domain.dns_ips] : true if value != null]) == 4
    )
    error_message = "domain needs either directory_id and role_arn, or fqdn, ou, secret_arn and dns_ips, and never a mix. Got ${jsonencode(var.domain)}."
  }

  validation {
    condition     = var.domain == null ? true : var.engine != "mariadb" && (var.domain.directory_id != null || contains(["oracle", "sqlserver", "db2"], local.family))
    error_message = "domain does not work with mariadb, and your own directory (fqdn) works only with Oracle, SQL Server and Db2. Got ${var.engine}."
  }

  validation {
    condition = var.domain == null ? true : alltrue([
      var.domain.directory_id == null || can(regex("^d-[0-9a-f]{10}$", var.domain.directory_id)),
      var.domain.role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.domain.role_arn)),
      var.domain.fqdn == null || can(regex("^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$", var.domain.fqdn)) && try(length(var.domain.fqdn) <= (local.family == "sqlserver" ? 47 : 64), false),
      var.domain.ou == null || can(regex("^(OU|ou)=[^=]+(,(OU|ou|DC|dc)=[^=]+)+$", var.domain.ou)),
      var.domain.secret_arn == null || can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", var.domain.secret_arn)),
      var.domain.dns_ips == null || try(length(var.domain.dns_ips) == 2 && alltrue([for ip in var.domain.dns_ips : can(cidrnetmask("${ip}/32"))]), false),
    ])
    error_message = "domain has a value with a wrong form: directory_id looks like d-1234567890, role_arn and secret_arn are ARNs, fqdn like corp.example.com with at most 64 characters, 47 for SQL Server, ou like OU=rds,DC=corp,DC=example,DC=com, dns_ips are two IPv4 addresses, twice the same one if you have only one. Got ${jsonencode(var.domain)}."
  }
}

variable "oracle" {
  description = "Only for Oracle. character_set (default AL32UTF8) and national_character_set (AL16UTF16 or UTF8): only for a new database, can never change. multi_tenant: only -cdb engines, allows more than one tenant database, default false, can never go back. tenant_databases: more tenant databases by your own label, at most 29, each with name (at most 8 letters and digits), master_user (like the input master_user) and character sets of its own. deletion_protection does not protect them: a label that you remove deletes the tenant database, with a last snapshot while final_snapshot is on. The first tenant database comes from database_name and master_user."
  type = object({
    character_set          = optional(string, null)
    national_character_set = optional(string, null)
    multi_tenant           = optional(bool, false)
    tenant_databases = optional(map(object({
      name = string
      master_user = object({
        name              = string
        secret_arn        = string
        secret_version_id = optional(string, null)
        password_version  = optional(number, 1)
      })
      character_set          = optional(string, null)
      national_character_set = optional(string, null)
    })), {})
  })
  default = null

  validation {
    condition     = var.oracle == null || local.family == "oracle"
    error_message = "oracle works only with an Oracle engine. Got ${var.engine}."
  }

  validation {
    condition = var.oracle == null ? true : alltrue(flatten([
      for database in concat([var.oracle], values(var.oracle.tenant_databases)) : [
        try(database.character_set, null) == null || contains(local.oracle_character_sets, try(coalesce(database.character_set, ""), "")),
        try(database.national_character_set, null) == null || contains(["AL16UTF16", "UTF8"], try(coalesce(database.national_character_set, ""), "")),
      ]
    ]))
    error_message = "oracle: character_set must be one of ${join(", ", local.oracle_character_sets)}, and national_character_set AL16UTF16 or UTF8."
  }

  validation {
    condition     = var.oracle == null ? true : var.oracle.character_set == null && var.oracle.national_character_set == null || var.restore == null && var.replica_of == null
    error_message = "oracle.character_set and national_character_set cannot be used with restore or replica_of, because they come from the source."
  }

  validation {
    condition     = var.oracle == null ? true : !var.oracle.multi_tenant || endswith(var.engine, "-cdb")
    error_message = "oracle.multi_tenant needs oracle-ee-cdb or oracle-se2-cdb. Got ${var.engine}."
  }

  validation {
    condition     = var.oracle == null ? true : length(var.oracle.tenant_databases) == 0 || var.oracle.multi_tenant && var.replica_of == null
    error_message = "oracle.tenant_databases needs multi_tenant = true, and belongs to the source, not to a database with replica_of."
  }

  validation {
    condition = var.oracle == null ? true : length(var.oracle.tenant_databases) <= 29 && alltrue([
      for label, database in var.oracle.tenant_databases : database != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && can(regex("^[A-Za-z][A-Za-z0-9]{0,7}$", database.name)) && !contains(["NULL", "RDSCDB", upper(coalesce(var.database_name, "ORCL"))], try(upper(database.name), ""))
    ]) && length(distinct([for database in values(var.oracle.tenant_databases) : try(upper(database.name), "")])) == length(var.oracle.tenant_databases)
    error_message = "oracle.tenant_databases allows at most 29 entries, not null. Labels have lowercase letters, digits and single -. name has 1 to 8 letters and digits, differs from all others and from database_name (${coalesce(var.database_name, "ORCL")}), and is not NULL or RDSCDB. Got ${jsonencode({ for label, database in try(var.oracle.tenant_databases, {}) : label => try(database.name, null) })}."
  }

  validation {
    condition = var.oracle == null ? true : alltrue([
      for database in values(var.oracle.tenant_databases) : can(regex("^[A-Za-z][A-Za-z0-9_]{0,15}$", database.master_user.name)) && !contains(["rdsadmin", "sys", "system"], try(lower(database.master_user.name), "")) && can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", database.master_user.secret_arn)) && try(database.master_user.secret_version_id == null || length(database.master_user.secret_version_id) >= 32 && length(database.master_user.secret_version_id) <= 64, false) && try(database.master_user.password_version >= 1 && floor(database.master_user.password_version) == database.master_user.password_version, false)
    ])
    error_message = "oracle.tenant_databases[*].master_user follows the rules of master_user: name with 1 to 16 letters, digits and _, secret_arn of a secret, secret_version_id with 32 to 64 characters, password_version a whole number from 1. Got ${jsonencode({ for label, database in try(var.oracle.tenant_databases, {}) : label => try(database.master_user, null) })}."
  }
}

variable "sql_server" {
  description = "Only for SQL Server. collation (such as Latin1_General_CI_AS, default SQL_Latin1_General_CP1_CI_AS) and time_zone (such as W. Europe Standard Time, default UTC): names of AWS, only for a new database, can never change. restart_parameters: names in parameters that work only after a restart (static at AWS). SQL Server is strict here: AWS refuses a parameter with the wrong kind. Names that start with rds. are known already."
  type = object({
    collation          = optional(string, null)
    time_zone          = optional(string, null)
    restart_parameters = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.sql_server == null || local.family == "sqlserver"
    error_message = "sql_server works only with a SQL Server engine. Got ${var.engine}."
  }

  validation {
    condition     = var.sql_server == null ? true : var.sql_server.collation == null && var.sql_server.time_zone == null || var.restore == null && var.replica_of == null
    error_message = "sql_server.collation and time_zone cannot be used with restore or replica_of, because they come from the source."
  }

  validation {
    condition     = var.sql_server == null ? true : (var.sql_server.collation == null || can(regex("^[A-Za-z][A-Za-z0-9]*(_[A-Za-z0-9]+)+$", var.sql_server.collation))) && (var.sql_server.time_zone == null || can(regex("^(UTC([+-][0-9]{2})?|Russia Time Zone [0-9]{1,2}|[A-Z][A-Za-z0-9. -]* Standard Time( \\([A-Za-z]+\\))?)$", var.sql_server.time_zone)))
    error_message = "sql_server.collation must look like Latin1_General_CI_AS, and time_zone like W. Europe Standard Time or UTC. Got ${jsonencode(var.sql_server)}."
  }

  validation {
    condition     = var.sql_server == null ? true : length(setsubtract(var.sql_server.restart_parameters, keys(var.parameters))) == 0
    error_message = "sql_server.restart_parameters must be names that are in parameters. Got ${jsonencode(try(var.sql_server.restart_parameters, []))}."
  }
}

variable "db2" {
  description = "Only for Db2. customer_id and site_id: your IBM numbers, required with bring-your-own-license, also for a replica of such a database. tls_port: the port that apps use, default 50443. Db2 needs a second port for TLS, and the module closes the one without TLS. time_zone (such as Europe/Berlin, default UTC): only for a new database, can never change."
  type = object({
    customer_id = optional(string, null)
    site_id     = optional(string, null)
    tls_port    = optional(number, 50443)
    time_zone   = optional(string, null)
  })
  default = null

  validation {
    condition     = var.db2 == null || local.family == "db2"
    error_message = "db2 works only with a Db2 engine. Got ${var.engine}."
  }

  validation {
    condition     = local.family != "db2" || var.replica_of != null ? true : (coalesce(var.license_model, "bring-your-own-license") == "bring-your-own-license") == (try(var.db2.customer_id, null) != null) && (try(var.db2.customer_id, null) != null) == (try(var.db2.site_id, null) != null)
    error_message = "db2.customer_id and db2.site_id are needed exactly when the license is bring-your-own-license, which db2-ce always has. Got license_model \"${coalesce(var.license_model, "null")}\" and ${jsonencode(var.db2)}."
  }

  validation {
    condition     = alltrue([for id in [try(var.db2.customer_id, null), try(var.db2.site_id, null)] : id == null || can(regex("^[0-9]+$", id))])
    error_message = "db2.customer_id and db2.site_id must have only digits. Got ${jsonencode(var.db2)}."
  }

  validation {
    condition     = var.db2 == null ? true : var.db2.tls_port >= 1150 && var.db2.tls_port <= 65535 && floor(var.db2.tls_port) == var.db2.tls_port && var.db2.tls_port != coalesce(var.port, 50000)
    error_message = "db2.tls_port must be a whole number from 1150 to 65535 and differ from port (${coalesce(var.port, 50000)}). Got ${try(var.db2.tls_port, 0)}."
  }

  validation {
    condition     = var.db2 == null ? true : var.db2.time_zone == null || can(regex("^[A-Z][A-Za-z]+/[A-Za-z0-9_+/-]+$|^UTC$", var.db2.time_zone)) && var.restore == null && var.replica_of == null
    error_message = "db2.time_zone must look like Europe/Berlin, and cannot be used with restore or replica_of, because it comes from the source. Got \"${try(coalesce(var.db2.time_zone, "null"), "null")}\"."
  }
}

variable "replicas" {
  description = "Read replicas in the same Region, by your own label. Each one is a database of its own with an own address and full price. instance_class: default like the main one. multi_az: default false. availability_zone: default AWS picks. deletion_protection: default true, set it to false and apply before you remove a replica. replica_mode: only and required for Oracle and Db2 engines that have replicas, open-read-only or mounted, see replica_of. Everything else is like the main one. At most 15, for Oracle 5. Needs backups. For Oracle and SQL Server only oracle-ee, oracle-ee-cdb and sqlserver-ee. Not for Db2: use replica_of from another Region."
  type = map(object({
    instance_class      = optional(string, null)
    multi_az            = optional(bool, false)
    availability_zone   = optional(string, null)
    deletion_protection = optional(bool, true)
    replica_mode        = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.replicas) <= 15 && alltrue([for label, replica in var.replicas : replica != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length("${coalesce(var.instance_name, "${var.application}-${var.environment}-${var.name}")}-${label}") <= 63])
    error_message = "replicas allows at most 15 entries, not null. Labels have lowercase letters, digits and single -, and the instance name with -<label> is at most 63 characters. Got ${join(", ", keys(var.replicas))}."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : try(replica.instance_class, null) == null || can(regex("^db\\.[a-z][a-z0-9]*\\.(micro|small|medium|large|xlarge|[0-9]+xlarge|metal(-[0-9]+xl)?)(\\.tpc[12]\\.mem[0-9]x)?$", replica.instance_class)) && !can(regex("^db\\.(t1|t2|m1|m2|m3|m4|r3|r4|x1|x1e)\\.", replica.instance_class))])
    error_message = "replicas[*].instance_class must look like db.r8g.large and not be of an old generation. Got ${jsonencode({ for label, replica in var.replicas : label => try(replica.instance_class, null) })}."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : try(replica.availability_zone, null) == null || !replica.multi_az && can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+[a-z]$", replica.availability_zone))])
    error_message = "replicas[*].availability_zone must look like us-east-1a, and only without multi_az. Got ${jsonencode({ for label, replica in var.replicas : label => try(replica.availability_zone, null) })}."
  }

  validation {
    condition     = length(var.replicas) == 0 || var.backup_retention_days > 0
    error_message = "replicas need backups: AWS makes a replica from a backup. Set backup_retention_days to at least 1."
  }

  validation {
    condition     = length(var.replicas) == 0 || local.replicas_possible && local.family != "db2"
    error_message = "replicas do not work with ${var.engine}. They work with postgres, mysql, mariadb, oracle-ee, oracle-ee-cdb and sqlserver-ee. For Db2 make a call with replica_of in another Region, because the provider cannot send the parameter group that a Db2 replica in the same Region needs."
  }

  validation {
    condition     = local.family != "oracle" || length(var.replicas) <= 5
    error_message = "replicas allows at most 5 entries for Oracle. Got ${length(var.replicas)}."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : try(local.has_replica_mode ? contains(["open-read-only", "mounted"], coalesce(replica.replica_mode, "none")) : replica.replica_mode == null, true)])
    error_message = "replicas[*].replica_mode must be open-read-only or mounted for Oracle, because it decides which license you need, and is not for other engines. Got ${jsonencode({ for label, replica in var.replicas : label => try(replica.replica_mode, null) })} for ${var.engine}."
  }

  validation {
    condition     = local.family != "sqlserver" || alltrue([for replica in values(var.replicas) : try(!replica.multi_az && !can(regex("\\.(micro|small|medium|large)$", coalesce(replica.instance_class, var.instance_class))), true)])
    error_message = "replicas of SQL Server cannot have multi_az and need at least 4 vCPU, such as db.r7i.xlarge. Got instance_class \"${var.instance_class}\" and ${jsonencode({ for label, replica in var.replicas : label => try(replica.instance_class, null) })}."
  }

  validation {
    condition     = local.open_source || alltrue([for replica in values(var.replicas) : !can(regex("^db\\.[a-z]+[0-9]+g", replica.instance_class))])
    error_message = "replicas[*].instance_class must not be of a Graviton type, because ${var.engine} runs only on Intel and AMD. Got ${jsonencode({ for label, replica in var.replicas : label => try(replica.instance_class, null) })}."
  }
}

variable "proxy" {
  description = "RDS Proxy in front of the database, off by default: it costs money also without traffic. For postgres, mysql, mariadb and SQL Server to 16.00, not with replica_of. proxy = {} takes iam_users, subnets, security groups, key and tags of the database. name: own name, else that of the database. iam_users and secrets: who may log in; SQL Server works only with secrets. role, managed_policy_arns and permissions_boundary_arn are for the role of the proxy only. The README of database/rds/proxy explains each field; its endpoints and network_type do not exist here, and Terraform ignores them without a message."
  type = object({
    name      = optional(string, null)
    iam_users = optional(set(string), null)
    secrets = optional(map(object({
      arn         = string
      kms_key_arn = optional(string, null)
      iam_login   = optional(bool, true)
    })), {})
    subnet_ids               = optional(list(string), null)
    security_group_ids       = optional(list(string), null)
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
    pool = optional(object({
      max_connections_percent      = optional(number, null)
      max_idle_connections_percent = optional(number, null)
      borrow_timeout_seconds       = optional(number, 120)
      init_query                   = optional(string, null)
      ignore_set_statements        = optional(bool, false)
    }), {})
    idle_client_timeout_seconds = optional(number, 1800)
    logs = optional(object({
      retention_days = optional(number, 3)
    }), {})
    alarms = optional(object({
      create        = optional(bool, false)
      sns_topic_arn = optional(string, null)
      disabled      = optional(set(string), [])
      thresholds    = optional(map(number), {})
    }), {})
    alerts = optional(map(object({
      sns_topic_arn = string
      events        = optional(set(string), ["deleted", "no_addresses", "target_removed", "throttled"])
      enabled       = optional(bool, true)
    })), {})
  })
  default = null

  validation {
    condition     = var.proxy == null || local.proxy_possible && !(local.family == "sqlserver" && startswith(var.engine_version, "17."))
    error_message = "proxy does not work with ${var.engine} ${var.engine_version}. AWS has RDS Proxy for postgres, mysql, mariadb and SQL Server 15.00 and 16.00, not for Oracle, Db2 and SQL Server 17.00. For the Developer Editions it is not confirmed."
  }

  validation {
    condition     = var.proxy == null || var.replica_of == null
    error_message = "proxy cannot be used with replica_of: RDS Proxy works only with the database that takes writes, not with a replica. Put it in front of the source, or add it after you have removed replica_of."
  }

  validation {
    condition     = var.proxy == null || !local.open_source ? true : length(var.proxy.iam_users == null ? var.iam_users : var.proxy.iam_users) + length(var.proxy.secrets) > 0
    error_message = "proxy needs at least one database user: iam_users of the database, proxy.iam_users or proxy.secrets."
  }

  validation {
    condition     = var.proxy == null || local.family != "sqlserver" ? true : length(var.proxy.secrets) > 0 && length(var.proxy.iam_users == null ? [] : var.proxy.iam_users) == 0
    error_message = "proxy of SQL Server needs proxy.secrets and no proxy.iam_users: AWS lets the proxy log in to SQL Server only with a password. Make a secret with username and password for each user, such as proxy = { secrets = { shop_app = { arn = \"arn:aws:secretsmanager:...\" } } }."
  }

  validation {
    condition     = var.proxy == null || !local.open_source ? true : var.iam_login || length(var.proxy.iam_users == null ? [] : var.proxy.iam_users) == 0
    error_message = "proxy.iam_users needs iam_login = true, because the proxy then logs in to the database with IAM. Or use proxy.secrets."
  }

  validation {
    condition     = var.proxy == null || !local.mysql_like || !contains(["1", "on", "true"], lower(lookup(var.parameters, "read_only", "0")))
    error_message = "proxy does not work with read_only = \"${lookup(var.parameters, "read_only", "0")}\" in parameters: AWS has no RDS Proxy for a mysql or mariadb database that is read-only."
  }
}

variable "backup_retention_days" {
  description = "Days to keep the automatic backups, 1 to 35. Within this time you can go back to any second, up to about 5 minutes ago. 0 turns backups off and deletes the existing ones: only for data that you can lose."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = var.backup_retention_days >= 0 && var.backup_retention_days <= 35 && floor(var.backup_retention_days) == var.backup_retention_days
    error_message = "backup_retention_days must be a whole number from 0 to 35. Got ${var.backup_retention_days}."
  }
}

variable "backup_window" {
  description = "Daily time for the backup in UTC, at least 30 minutes, such as 02:00-03:00. Not at the same time as maintenance_window. By default AWS picks one. Removing it later keeps the last window."
  type        = string
  default     = null

  validation {
    condition     = var.backup_window == null || can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_window))
    error_message = "backup_window must look like 02:00-03:00, in UTC. Got \"${coalesce(var.backup_window, "null")}\"."
  }
}

variable "backup_copy" {
  description = "Copies every automatic backup to one more Region, off by default, costs extra. region: the other Region. kms_key_arn: a KMS key in that Region. retention_days: 1 to 35, default 7. A change of any field stops the copy and starts a new one."
  type = object({
    region         = string
    kms_key_arn    = string
    retention_days = optional(number, 7)
  })
  default = null

  validation {
    condition     = var.backup_copy == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", var.backup_copy.region))
    error_message = "backup_copy.region must look like us-west-2. Got \"${try(coalesce(var.backup_copy.region, "null"), "null")}\"."
  }

  validation {
    condition     = var.backup_copy == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.backup_copy.kms_key_arn)) && try(split(":", var.backup_copy.kms_key_arn)[3] == var.backup_copy.region, false)
    error_message = "backup_copy.kms_key_arn must be the ARN of a KMS key in ${try(coalesce(var.backup_copy.region, "the other Region"), "the other Region")}. Got \"${try(coalesce(var.backup_copy.kms_key_arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.backup_copy == null ? true : try(var.backup_copy.retention_days >= 1 && var.backup_copy.retention_days <= 35 && floor(var.backup_copy.retention_days) == var.backup_copy.retention_days, false)
    error_message = "backup_copy.retention_days must be a whole number from 1 to 35. Got ${try(coalesce(var.backup_copy.retention_days, 0), 0)}."
  }

  validation {
    condition     = var.backup_copy == null || var.backup_retention_days > 0 && var.replica_of == null
    error_message = "backup_copy needs backup_retention_days of at least 1, and is for the source, not for a database with replica_of."
  }
}

variable "maintenance_window" {
  description = "Weekly time for updates in UTC, at least 30 minutes, such as sun:03:00-sun:04:00. Also changes of this module that stop the database wait for it, see updates. By default AWS picks one. Removing it later keeps the last window."
  type        = string
  default     = null

  validation {
    condition     = var.maintenance_window == null || can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance_window))
    error_message = "maintenance_window must look like sun:03:00-sun:04:00, in lowercase and in UTC. Got \"${coalesce(var.maintenance_window, "null")}\"."
  }
}

variable "updates" {
  description = "How changes reach the database. immediately: at once and not in the maintenance window, default false. auto_minor: AWS installs new minor versions in the window, default true. allow_major: allows a higher major version, default false; needs immediately."
  type = object({
    immediately = optional(bool, false)
    auto_minor  = optional(bool, true)
    allow_major = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.updates.auto_minor || length(split(".", var.engine_version)) == local.version_parts_of_major
    error_message = "engine_version \"${var.engine_version}\" has a minor version, but updates.auto_minor lets AWS raise it, and the next plan would try to go back. Leave out the minor version, or set updates.auto_minor = false."
  }

  validation {
    condition     = !var.updates.allow_major || var.updates.immediately
    error_message = "updates.allow_major needs updates.immediately. In the maintenance window the upgrade would still use the old parameter group when Terraform deletes it, and the apply would fail."
  }
}

variable "deletion_protection" {
  description = "AWS refuses to delete the database. On by default. Set it to false and apply before you destroy it. It does not protect the databases in oracle.tenant_databases."
  type        = bool
  default     = true
  nullable    = false
}

variable "final_snapshot" {
  description = "When the database is deleted, AWS makes a last snapshot <instance name>-final and keeps the automatic backups until they end. On by default. The snapshot costs money until you delete it. Does nothing for a database with replica_of, because AWS makes none there."
  type        = bool
  default     = true
  nullable    = false
}

variable "ca_certificate" {
  description = "Certificate authority for TLS: rds-ca-rsa2048-g1, rds-ca-rsa4096-g1 or rds-ca-ecc384-g1. By default the one of your account, which is rds-ca-rsa2048-g1 if nobody changed it."
  type        = string
  default     = null

  validation {
    condition     = var.ca_certificate == null || contains(["rds-ca-rsa2048-g1", "rds-ca-rsa4096-g1", "rds-ca-ecc384-g1"], coalesce(var.ca_certificate, "null"))
    error_message = "ca_certificate must be rds-ca-rsa2048-g1, rds-ca-rsa4096-g1 or rds-ca-ecc384-g1. Got \"${coalesce(var.ca_certificate, "null")}\"."
  }
}

variable "associated_roles" {
  description = "Roles that the database uses itself, as feature => role ARN. postgres: s3Import, s3Export and Lambda. SQL Server and Db2: S3_INTEGRATION. Oracle: S3_INTEGRATION and EFS_INTEGRATION, together with the option of the same name in options. The roles are yours, must trust rds.amazonaws.com and allow only the bucket, function or file system. mysql and mariadb have no such feature."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setsubtract(keys(var.associated_roles), local.role_features)) == 0
    error_message = "associated_roles ${length(local.role_features) == 0 ? "does not work with ${var.engine}" : "takes ${join(", ", local.role_features)} for ${var.engine}, written like this"}. Got ${join(", ", keys(var.associated_roles))}."
  }

  validation {
    condition     = local.family != "oracle" || var.replica_of != null || setintersection(keys(var.options), ["EFS_INTEGRATION", "S3_INTEGRATION"]) == toset(keys(var.associated_roles))
    error_message = "associated_roles and options of Oracle must both have S3_INTEGRATION, and both EFS_INTEGRATION, because AWS needs the role and the option. Got roles ${jsonencode(keys(var.associated_roles))} and options ${jsonencode(keys(var.options))}."
  }

  validation {
    condition     = alltrue([for arn in values(var.associated_roles) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "associated_roles must be ARNs of IAM roles. Got ${jsonencode(var.associated_roles)}."
  }
}

variable "integrations" {
  description = "Sends all changes to Amazon Redshift or a SageMaker lakehouse (zero-ETL), by your own label, off by default. target_arn: the Redshift namespace or catalog, which must allow it. data_filter: which tables, such as include: orders.public.*. Works with postgres, mysql and Oracle 19. postgres and Oracle need a data_filter and have only Redshift as a target. The module sets the parameters that AWS needs. A running database must be restarted before the integration is made, see the README. At most 5."
  type = map(object({
    target_arn  = string
    data_filter = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.integrations) <= 5 && alltrue([for label, integration in var.integrations : integration != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length("${coalesce(var.instance_name, "${var.application}-${var.environment}-${var.name}")}-${label}") <= 63])
    error_message = "integrations allows at most 5 entries, not null. Labels have lowercase letters, digits and single -, and the instance name with -<label> is at most 63 characters. Got ${join(", ", keys(var.integrations))}."
  }

  validation {
    condition     = alltrue([for integration in values(var.integrations) : can(regex("^arn:aws[a-z-]*:(redshift:[a-z0-9-]+:[0-9]{12}:namespace:|redshift-serverless:[a-z0-9-]+:[0-9]{12}:namespace/|glue:[a-z0-9-]+:[0-9]{12}:catalog/).+$", integration.target_arn))])
    error_message = "integrations[*].target_arn must be the ARN of a Redshift namespace, a Redshift Serverless namespace or a Glue catalog. Got ${jsonencode({ for label, integration in var.integrations : label => try(integration.target_arn, null) })}."
  }

  validation {
    condition     = alltrue([for integration in values(var.integrations) : try(integration.data_filter, null) == null || can(regex("^(include|exclude): ?.+$", integration.data_filter))])
    error_message = "integrations[*].data_filter must start with include: or exclude:. Got ${jsonencode({ for label, integration in var.integrations : label => try(integration.data_filter, null) })}."
  }

  validation {
    condition     = length(var.integrations) == 0 || var.backup_retention_days > 0 && var.replica_of == null
    error_message = "integrations need backup_retention_days of at least 1, and belong to the source, not to a database with replica_of."
  }

  validation {
    condition     = local.family == "mysql" || alltrue([for integration in values(var.integrations) : try(integration.data_filter, null) != null && !can(regex(":glue:", integration.target_arn))])
    error_message = "integrations of postgres and Oracle need a data_filter, such as include: orders.*.*, and go only to Amazon Redshift. A SageMaker lakehouse works only with mysql."
  }

  validation {
    condition     = length(var.integrations) == 0 || contains({ mysql = ["8", "9"], postgres = ["15", "16", "17"], oracle = ["19"], mariadb = [], sqlserver = [], db2 = [] }[local.family], split(".", var.engine_version)[0])
    error_message = "integrations work with mysql, with postgres 15, 16 and 17, and with Oracle 19. AWS does not list others. Got ${var.engine} ${var.engine_version}."
  }
}

variable "insights" {
  description = "Database Insights: standard (default) keeps 7 days of load data and single queries without a charge, advanced keeps 15 months and costs money, off turns it off. AWS does not have it for mysql and mariadb on micro and small instances: standard then does nothing."
  type        = string
  default     = "standard"
  nullable    = false

  validation {
    condition     = contains(["standard", "advanced", "off"], var.insights)
    error_message = "insights must be standard, advanced or off. Got \"${var.insights}\"."
  }

  validation {
    condition     = var.insights != "advanced" || !local.mysql_like || !anytrue([for class in concat([var.instance_class], [for replica in values(var.replicas) : try(coalesce(replica.instance_class, var.instance_class), "")]) : can(regex("^db\\.t[0-9][a-z]*\\.(micro|small)$", class))])
    error_message = "insights cannot be advanced for mysql and mariadb on micro and small instances. Got instance_class \"${var.instance_class}\". Use a larger one for the database and its replicas."
  }
}

variable "enhanced_monitoring" {
  description = "Values of the operating system in CloudWatch Logs. interval_seconds: 0 (default, off), 1, 5, 10, 15, 30 or 60. It costs the price of the logs. They go to the group RDSOSMetrics, which all databases of the account share."
  type = object({
    interval_seconds = optional(number, 0)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 5, 10, 15, 30, 60], var.enhanced_monitoring.interval_seconds)
    error_message = "enhanced_monitoring.interval_seconds must be 0, 1, 5, 10, 15, 30 or 60. Got ${var.enhanced_monitoring.interval_seconds}."
  }
}

variable "role" {
  description = "Your own role for enhanced_monitoring, as { arn }. It must trust monitoring.rds.amazonaws.com. By default the module makes one that can only write to the group RDSOSMetrics."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.role == null || length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }

  validation {
    condition     = var.enhanced_monitoring.interval_seconds > 0 || var.role == null && length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "role, managed_policy_arns and permissions_boundary_arn are only for enhanced_monitoring, which is off."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role of the module, as ARNs."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies. Got ${jsonencode(var.managed_policy_arns)}."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits what the role of the module can do."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "logs" {
  description = "Logs of the database and its replicas in CloudWatch, off by default. types for postgres: postgresql, upgrade, iam-db-auth-error; mysql and mariadb: error, slowquery, general, audit, iam-db-auth-error; Oracle: alert, audit, listener, trace; SQL Server: error, agent; Db2: diag.log, notify.log, slowquery (needs insights = \"advanced\"). The default is always the first one of its list. The module sets the parameters that they need. Logs can have parts of your data in SQL texts. audit_events and audit_excluded_users belong to the type audit of mysql and mariadb. retention_days: default 3, 0 never ends."
  type = object({
    create               = optional(bool, false)
    types                = optional(set(string), null)
    retention_days       = optional(number, 3)
    audit_events         = optional(set(string), ["CONNECT", "QUERY_DCL", "QUERY_DDL"])
    audit_excluded_users = optional(set(string), ["rdsadmin"])
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.logs.types == null ? true : length(var.logs.types) > 0 && length(setsubtract(var.logs.types, local.log_type_choices)) == 0
    error_message = "logs.types takes ${join(", ", local.log_type_choices)} for ${var.engine}, at least one. Got ${jsonencode(var.logs.types)}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_days)
    error_message = "logs.retention_days must be 0 (never ends), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.logs.retention_days}."
  }

  validation {
    condition     = length(var.logs.audit_events) > 0 && length(setsubtract(var.logs.audit_events, concat(["CONNECT", "QUERY", "QUERY_DCL", "QUERY_DDL", "QUERY_DML", "QUERY_DML_NO_SELECT"], var.engine == "mariadb" ? ["TABLE"] : []))) == 0
    error_message = "logs.audit_events takes CONNECT, QUERY, QUERY_DCL, QUERY_DDL, QUERY_DML and QUERY_DML_NO_SELECT, for mariadb also TABLE, at least one. Got ${jsonencode(var.logs.audit_events)}."
  }

  validation {
    condition     = alltrue([for user in var.logs.audit_excluded_users : can(regex("^[A-Za-z0-9_.@-]+$", user))])
    error_message = "logs.audit_excluded_users must be names of database users. Got ${jsonencode(var.logs.audit_excluded_users)}."
  }

  validation {
    condition     = !contains(coalesce(var.logs.types, []), "iam-db-auth-error") || var.iam_login
    error_message = "logs.types iam-db-auth-error needs iam_login = true."
  }

  validation {
    condition     = local.family != "db2" || !contains(coalesce(var.logs.types, []), "slowquery") || var.insights == "advanced"
    error_message = "logs.types slowquery of Db2 needs insights = \"advanced\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms of the database and its replicas, off by default. disabled skips a key for all, or for one replica as <label>_<key>. thresholds changes them for all. connections and memory exist only with an entry in thresholds, because only you know what is normal. The README lists all keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(keys(var.alarms.thresholds), keys(local.metric_alarms))) == 0 && length(setsubtract(var.alarms.disabled, concat(keys(local.metric_alarms), flatten([for label in keys(var.replicas) : [for key in keys(local.metric_alarms) : "${label}_${key}"]])))) == 0
    error_message = "alarms.thresholds takes ${join(", ", keys(local.metric_alarms))}. disabled takes the same, or <label of a replica>_<key>. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (key != "cpu" || threshold <= 100), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for cpu, which is percent. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition = alltrue([
      !contains(keys(var.alarms.thresholds), "transaction_ids") || var.engine == "postgres",
      !contains(keys(var.alarms.thresholds), "log_storage") || var.storage.dedicated_log_volume,
      !contains(keys(var.alarms.thresholds), "replica_lag") || local.family != "db2" && (var.replica_of != null || length(var.replicas) > 0),
      !contains(keys(var.alarms.thresholds), "surplus_credits") || length([for class in concat([var.instance_class], [for replica in values(var.replicas) : try(coalesce(replica.instance_class, var.instance_class), "")]) : class if startswith(class, "db.t")]) > 0,
    ])
    error_message = "alarms.thresholds has a key that does nothing here: transaction_ids needs postgres, log_storage needs storage.dedicated_log_volume, replica_lag needs replicas or replica_of and is not measured for Db2, surplus_credits needs a db.t instance. Got ${join(", ", keys(var.alarms.thresholds))}."
  }
}

variable "alerts" {
  description = "Messages about the database and its replicas to an SNS topic, by your own label, off by default. events: availability, backup, configuration_change, deletion, failover, failure, low_storage, maintenance, notification, read_replica, recovery; default availability, deletion, failover, failure and low_storage. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["availability", "deletion", "failover", "failure", "low_storage"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = var.proxy == null ? true : length(setintersection(keys(var.alerts), [for label in keys(var.proxy.alerts) : "proxy-${label}"])) == 0
    error_message = "alerts and proxy.alerts give the same rule name: the label proxy-<label> in alerts is taken by <label> in proxy.alerts. Use another label. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-rds-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-rds-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["availability", "backup", "configuration_change", "deletion", "failover", "failure", "low_storage", "maintenance", "notification", "read_replica", "recovery"])) == 0, false)])
    error_message = "alerts[*].events takes availability, backup, configuration_change, deletion, failover, failure, low_storage, maintenance, notification, read_replica and recovery, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
