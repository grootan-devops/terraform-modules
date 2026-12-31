resource "aws_ecr_account_setting" "this" {
  for_each = local.account_settings

  name  = each.key
  value = each.value
}

resource "aws_ecr_registry_scanning_configuration" "this" {
  scan_type = var.scanning.type

  dynamic "rule" {
    for_each = local.scan_rules

    content {
      scan_frequency = rule.key

      dynamic "repository_filter" {
        for_each = rule.value

        content {
          filter      = repository_filter.value
          filter_type = "WILDCARD"
        }
      }
    }
  }

  depends_on = [aws_ecr_account_setting.this]
}

resource "aws_ecr_replication_configuration" "this" {
  count = length(var.replication) > 0 ? 1 : 0

  replication_configuration {
    dynamic "rule" {
      for_each = var.replication

      content {
        dynamic "destination" {
          for_each = concat(
            [for region in sort(rule.value.regions) : { region = region, account_id = data.aws_caller_identity.current.account_id }],
            flatten([for account_id, regions in rule.value.accounts : [for region in sort(regions) : { region = region, account_id = account_id }]]),
          )

          content {
            region      = destination.value.region
            registry_id = destination.value.account_id
          }
        }

        dynamic "repository_filter" {
          for_each = rule.value.prefixes

          content {
            filter      = repository_filter.value
            filter_type = "PREFIX_MATCH"
          }
        }
      }
    }
  }
}

resource "aws_ecr_registry_policy" "this" {
  count = length(local.registry_statements) > 0 ? 1 : 0

  policy = jsonencode({ Version = "2012-10-17", Statement = local.registry_statements })

  depends_on = [aws_ecr_account_setting.this]
}

resource "aws_ecr_pull_time_update_exclusion" "this" {
  for_each = var.ignore_pulls_by

  principal_arn = each.value
}
