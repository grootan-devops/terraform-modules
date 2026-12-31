resource "aws_glue_security_configuration" "this" {
  count = local.has_runs ? 1 : 0

  name = "${local.rendered_name}-${substr(md5(join("", local.own_keys)), 0, 8)}"

  encryption_configuration {
    cloudwatch_encryption {
      cloudwatch_encryption_mode = "DISABLED"
    }

    job_bookmarks_encryption {
      job_bookmarks_encryption_mode = var.encryption == "customer_key" ? "CSE-KMS" : "DISABLED"
      kms_key_arn                   = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
    }

    s3_encryption {
      s3_encryption_mode = var.encryption == "customer_key" ? "SSE-KMS" : "DISABLED"
      kms_key_arn        = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_glue_job" "this" {
  for_each = var.jobs

  name                      = "${local.rendered_name}-${each.key}"
  description               = each.value.description
  role_arn                  = each.value.role == null ? module.job_roles[each.key].arn : each.value.role.arn
  glue_version              = each.value.glue_version
  worker_type               = local.worker_types[each.key]
  number_of_workers         = each.value.workers
  execution_class           = each.value.type == "streaming" ? null : each.value.flex ? "FLEX" : "STANDARD"
  max_retries               = each.value.retries
  timeout                   = each.value.timeout_minutes != null ? each.value.timeout_minutes : each.value.type == "streaming" ? null : 60
  job_run_queuing_enabled   = each.value.queue
  maintenance_window        = each.value.maintenance_window
  connections               = [for connection in each.value.connections : aws_glue_connection.this[connection].name]
  default_arguments         = local.job_arguments[each.key]
  non_overridable_arguments = length(each.value.fixed_arguments) == 0 ? null : each.value.fixed_arguments
  security_configuration    = aws_glue_security_configuration.this[0].name
  tags                      = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  command {
    name            = each.value.type == "streaming" ? "gluestreaming" : "glueetl"
    script_location = each.value.script
    python_version  = "3"
  }

  execution_property {
    max_concurrent_runs = each.value.concurrent_runs
  }

  dynamic "notification_property" {
    for_each = each.value.late_after_minutes == null ? [] : [each.value.late_after_minutes]

    content {
      notify_delay_after = notification_property.value
    }
  }

  depends_on = [module.job_logs, module.job_roles]
}

resource "aws_glue_crawler" "this" {
  for_each = var.crawlers

  name                   = "${local.rendered_name}-${each.key}"
  description            = each.value.description
  database_name          = lookup(local.database_names, each.value.database, each.value.database)
  role                   = each.value.role == null ? module.crawler_roles[each.key].arn : each.value.role.arn
  schedule               = each.value.schedule
  table_prefix           = each.value.table_prefix
  configuration          = each.value.configuration != null || length(each.value.catalog) == 0 ? each.value.configuration : jsonencode({ Version = 1.0, Grouping = { TableGroupingPolicy = "CombineCompatibleSchemas" } })
  security_configuration = aws_glue_security_configuration.this[0].name
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  schema_change_policy {
    update_behavior = each.value.on_change == "update" && !each.value.new_folders_only ? "UPDATE_IN_DATABASE" : "LOG"
    delete_behavior = each.value.new_folders_only ? "LOG" : { log = "LOG", deprecate = "DEPRECATE_IN_DATABASE", delete = "DELETE_FROM_DATABASE" }[each.value.on_delete]
  }

  recrawl_policy {
    recrawl_behavior = each.value.new_folders_only ? "CRAWL_NEW_FOLDERS_ONLY" : length([for source in each.value.s3 : source if source.queue != null]) > 0 ? "CRAWL_EVENT_MODE" : "CRAWL_EVERYTHING"
  }

  lake_formation_configuration {
    use_lake_formation_credentials = each.value.lake_formation
  }

  dynamic "s3_target" {
    for_each = each.value.s3

    content {
      path            = s3_target.value.path
      exclusions      = s3_target.value.exclude
      sample_size     = s3_target.value.sample_size
      event_queue_arn = s3_target.value.queue == null ? null : s3_target.value.queue.arn
      connection_name = s3_target.value.connection == null ? null : aws_glue_connection.this[s3_target.value.connection].name
    }
  }

  dynamic "iceberg_target" {
    for_each = length(each.value.iceberg) > 0 ? [each.value.iceberg] : []

    content {
      paths                   = iceberg_target.value
      maximum_traversal_depth = 10
    }
  }

  dynamic "hudi_target" {
    for_each = length(each.value.hudi) > 0 ? [each.value.hudi] : []

    content {
      paths                   = hudi_target.value
      maximum_traversal_depth = 10
    }
  }

  dynamic "delta_target" {
    for_each = length(each.value.delta) > 0 ? [each.value.delta] : []

    content {
      delta_tables              = delta_target.value
      write_manifest            = false
      create_native_delta_table = true
    }
  }

  dynamic "jdbc_target" {
    for_each = each.value.jdbc

    content {
      connection_name            = aws_glue_connection.this[jdbc_target.value.connection].name
      path                       = jdbc_target.value.path
      exclusions                 = jdbc_target.value.exclude
      enable_additional_metadata = length(jdbc_target.value.metadata) == 0 ? null : jdbc_target.value.metadata
    }
  }

  dynamic "mongodb_target" {
    for_each = each.value.mongodb

    content {
      connection_name = aws_glue_connection.this[mongodb_target.value.connection].name
      path            = mongodb_target.value.path
      scan_all        = mongodb_target.value.scan_all
    }
  }

  dynamic "dynamodb_target" {
    for_each = each.value.dynamodb

    content {
      path      = dynamodb_target.value.table
      scan_all  = dynamodb_target.value.scan_all
      scan_rate = dynamodb_target.value.scan_rate
    }
  }

  dynamic "catalog_target" {
    for_each = each.value.catalog

    content {
      database_name = lookup(local.database_names, catalog_target.value.database, catalog_target.value.database)
      tables        = catalog_target.value.tables
    }
  }

  depends_on = [module.crawler_roles]
}

resource "aws_glue_connection" "this" {
  for_each = var.connections

  name                  = "${local.rendered_name}-${each.key}"
  description           = each.value.description
  connection_type       = each.value.type
  connection_properties = local.connection_properties[each.key]
  tags                  = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "authentication_configuration" {
    for_each = each.value.oauth2 == null ? [] : [each.value.oauth2]

    content {
      authentication_type = "OAUTH2"
      secret_arn          = each.value.secret.arn

      oauth2_properties {
        oauth2_grant_type        = "CLIENT_CREDENTIALS"
        token_url                = authentication_configuration.value.token_url
        token_url_parameters_map = authentication_configuration.value.parameters

        oauth2_client_application {
          user_managed_client_application_client_id = authentication_configuration.value.client_id
        }
      }
    }
  }

  dynamic "physical_connection_requirements" {
    for_each = each.value.network == null ? [] : [each.value.network]

    content {
      subnet_id              = physical_connection_requirements.value.subnet_id
      availability_zone      = physical_connection_requirements.value.availability_zone
      security_group_id_list = physical_connection_requirements.value.security_group_ids
    }
  }
}

resource "aws_glue_data_quality_ruleset" "this" {
  for_each = var.quality_rules

  name        = "${local.rendered_name}-${each.key}"
  description = each.value.description
  ruleset     = each.value.rules
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "target_table" {
    for_each = each.value.table == null ? [] : [each.value.table]

    content {
      database_name = lookup(local.database_names, target_table.value.database, target_table.value.database)
      table_name    = target_table.value.name
    }
  }

  depends_on = [aws_glue_catalog_table.iceberg, aws_glue_catalog_table.files]
}

resource "aws_glue_registry" "this" {
  count = length(var.schemas) > 0 ? 1 : 0

  registry_name = local.rendered_name
  tags          = local.tags
}

resource "aws_glue_schema" "this" {
  for_each = var.schemas

  schema_name       = each.key
  registry_arn      = aws_glue_registry.this[0].arn
  data_format       = each.value.format
  compatibility     = each.value.compatibility
  description       = each.value.description
  schema_definition = each.value.definition
  tags              = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
