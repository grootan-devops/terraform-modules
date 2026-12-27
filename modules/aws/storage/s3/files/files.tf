resource "aws_s3files_file_system" "this" {
  bucket                = var.bucket_arn
  prefix                = var.prefix
  role_arn              = local.sync_role_arn
  kms_key_id            = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
  accept_bucket_warning = var.accept_large_bucket ? true : null
  tags                  = local.tags

  depends_on = [module.sync_role]
}

resource "aws_s3files_synchronization_configuration" "this" {
  file_system_id = aws_s3files_file_system.this.id

  dynamic "import_data_rule" {
    for_each = local.cache_rules

    content {
      prefix         = import_data_rule.key
      size_less_than = import_data_rule.value.max_bytes
      trigger        = local.load_triggers[import_data_rule.value.load_on]
    }
  }

  expiration_data_rule {
    days_after_last_access = var.cache.unused_days
  }
}

resource "aws_s3files_access_point" "this" {
  for_each = var.access_points

  file_system_id = aws_s3files_file_system.this.id
  tags           = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  posix_user {
    uid            = each.value.uid
    gid            = each.value.gid
    secondary_gids = length(each.value.secondary_gids) > 0 ? each.value.secondary_gids : null
  }

  root_directory {
    path = each.value.path == null ? "/${each.key}" : each.value.path

    dynamic "creation_permissions" {
      for_each = each.value.path == "/" ? [] : [each.value]

      content {
        owner_uid   = creation_permissions.value.uid
        owner_gid   = creation_permissions.value.gid
        permissions = creation_permissions.value.permissions
      }
    }
  }
}

resource "aws_s3files_file_system_policy" "this" {
  count = local.has_policy ? 1 : 0

  file_system_id = aws_s3files_file_system.this.id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [for statement in local.policy_statements : { for key, value in statement : key => value if key != "Condition" || length(value) > 0 }]
  })
}
