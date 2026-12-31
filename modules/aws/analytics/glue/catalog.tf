resource "aws_glue_catalog_database" "this" {
  for_each = var.databases

  name         = local.wanted_database_names[each.key]
  description  = each.value.description
  location_uri = each.value.location
  tags         = merge(local.tags, { Name = local.wanted_database_names[each.key] })

  lifecycle {
    ignore_changes = [name]

    postcondition {
      condition     = self.name == local.wanted_database_names[each.key]
      error_message = "databases[\"${each.key}\"] is ${self.name}, and the inputs now ask for ${local.wanted_database_names[each.key]}. A new name would delete the database with its list of tables. Set name = \"${self.name}\", or use a new label and move the tables."
    }
  }
}

resource "aws_glue_catalog_database" "link" {
  for_each = var.linked_databases

  name = coalesce(each.value.name, "${local.table_name}_${replace(each.key, "-", "_")}")

  target_database {
    catalog_id    = each.value.account_id
    database_name = each.value.database
    region        = each.value.region
  }
}

resource "terraform_data" "iceberg_table" {
  for_each = local.iceberg_tables

  input = local.iceberg_first[each.key]

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output == local.iceberg_first[each.key]
      error_message = "tables[\"${each.key}\"]: database, name, location, columns, partition_by, sort_by and key_columns of an Iceberg table are only for the first time. Take the old values back, and change the table with ALTER TABLE in a job or in Athena."
    }
  }
}

resource "aws_glue_catalog_table" "iceberg" {
  for_each = local.iceberg_tables

  name          = local.table_names[each.key]
  database_name = lookup(local.database_names, each.value.database, each.value.database)
  description   = each.value.description
  table_type    = "EXTERNAL_TABLE"

  open_table_format_input {
    iceberg_input {
      metadata_operation = "CREATE"
      version            = "2"

      iceberg_table_input {
        location   = each.value.location
        properties = each.value.properties

        schema {
          type                 = "struct"
          identifier_field_ids = length(each.value.key_columns) == 0 ? null : [for name in each.value.key_columns : index([for column in each.value.columns : column.name], name) + 1]

          dynamic "fields" {
            for_each = each.value.columns

            content {
              id       = fields.key + 1
              name     = fields.value.name
              type     = startswith(fields.value.type, "{") ? fields.value.type : jsonencode(fields.value.type)
              required = fields.value.required
              doc      = fields.value.comment
            }
          }
        }

        dynamic "partition_spec" {
          for_each = length(each.value.partition_by) > 0 ? [each.value.partition_by] : []

          content {
            dynamic "fields" {
              for_each = partition_spec.value

              content {
                name      = fields.value.transform == "identity" ? fields.value.column : "${fields.value.column}_${replace(replace(fields.value.transform, "[", "_"), "]", "")}"
                source_id = index([for column in each.value.columns : column.name], fields.value.column) + 1
                transform = fields.value.transform
              }
            }
          }
        }

        dynamic "sort_order" {
          for_each = length(each.value.sort_by) > 0 ? [each.value.sort_by] : []

          content {
            order_id = 1

            dynamic "fields" {
              for_each = sort_order.value

              content {
                source_id  = index([for column in each.value.columns : column.name], fields.value.column) + 1
                direction  = fields.value.direction
                null_order = "nulls-${fields.value.nulls}"
                transform  = fields.value.transform
              }
            }
          }
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [name, database_name, description, open_table_format_input, owner, parameters, partition_keys, retention, storage_descriptor, table_type]
  }

  depends_on = [terraform_data.iceberg_table]
}

resource "aws_glue_catalog_table" "files" {
  for_each = local.file_tables

  name          = local.table_names[each.key]
  database_name = lookup(local.database_names, each.value.database, each.value.database)
  description   = each.value.description
  table_type    = "EXTERNAL_TABLE"
  parameters    = merge({ EXTERNAL = "TRUE", classification = each.value.format }, each.value.properties)

  storage_descriptor {
    location      = each.value.location
    input_format  = local.file_formats[each.value.format].input
    output_format = local.file_formats[each.value.format].output

    ser_de_info {
      serialization_library = local.file_formats[each.value.format].serde
      parameters            = each.value.serde_parameters
    }

    dynamic "columns" {
      for_each = each.value.columns

      content {
        name    = columns.value.name
        type    = columns.value.type
        comment = columns.value.comment
      }
    }
  }

  dynamic "partition_keys" {
    for_each = each.value.partition_keys

    content {
      name = partition_keys.value.name
      type = partition_keys.value.type
    }
  }
}

resource "aws_glue_catalog_table_optimizer" "compaction" {
  for_each = local.optimized_tables

  catalog_id    = local.account_id
  database_name = aws_glue_catalog_table.iceberg[each.key].database_name
  table_name    = aws_glue_catalog_table.iceberg[each.key].name
  type          = "compaction"

  configuration {
    enabled  = true
    role_arn = module.optimizer_role[0].arn

    dynamic "compaction_configuration" {
      for_each = each.value.optimize.compaction == null ? [] : [each.value.optimize.compaction]

      content {
        iceberg_configuration {
          strategy              = compaction_configuration.value.strategy
          min_input_files       = compaction_configuration.value.min_files
          delete_file_threshold = compaction_configuration.value.min_deletes
        }
      }
    }
  }

  depends_on = [module.optimizer_role]
}

resource "aws_glue_catalog_table_optimizer" "retention" {
  for_each = local.optimized_tables

  catalog_id    = local.account_id
  database_name = aws_glue_catalog_table.iceberg[each.key].database_name
  table_name    = aws_glue_catalog_table.iceberg[each.key].name
  type          = "retention"

  configuration {
    enabled  = true
    role_arn = module.optimizer_role[0].arn

    retention_configuration {
      iceberg_configuration {
        snapshot_retention_period_in_days = each.value.optimize.snapshot_days
        number_of_snapshots_to_retain     = each.value.optimize.keep_snapshots
        clean_expired_files               = true
        run_rate_in_hours                 = each.value.optimize.every_hours
      }
    }
  }

  depends_on = [module.optimizer_role]
}

resource "aws_glue_catalog_table_optimizer" "orphan_files" {
  for_each = local.optimized_tables

  catalog_id    = local.account_id
  database_name = aws_glue_catalog_table.iceberg[each.key].database_name
  table_name    = aws_glue_catalog_table.iceberg[each.key].name
  type          = "orphan_file_deletion"

  configuration {
    enabled  = true
    role_arn = module.optimizer_role[0].arn

    orphan_file_deletion_configuration {
      iceberg_configuration {
        orphan_file_retention_period_in_days = each.value.optimize.orphan_days
        run_rate_in_hours                    = each.value.optimize.every_hours
      }
    }
  }

  depends_on = [module.optimizer_role]
}
