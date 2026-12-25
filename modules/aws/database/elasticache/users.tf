ephemeral "aws_secretsmanager_secret_version" "user" {
  for_each = local.password_users

  secret_id  = each.value.secret_arn
  version_id = each.value.secret_version_id

  lifecycle {
    postcondition {
      condition     = !can(keys(jsondecode(self.secret_string))) || can(jsondecode(self.secret_string).password)
      error_message = "The secret of users[\"${each.key}\"] is JSON without the key password. Store {\"password\": \"...\"} or only the password."
    }
  }
}

resource "aws_elasticache_user" "this" {
  for_each = var.users

  user_id              = "${local.cluster_name}-${each.key}"
  user_name            = "${local.cluster_name}-${each.key}"
  engine               = var.engine
  access_string        = each.value.access_string
  passwords_wo         = each.value.password == null ? null : try(jsondecode(ephemeral.aws_secretsmanager_secret_version.user[each.key].secret_string).password, ephemeral.aws_secretsmanager_secret_version.user[each.key].secret_string)
  passwords_wo_version = each.value.password == null ? null : each.value.password.password_version
  tags                 = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "authentication_mode" {
    for_each = each.value.password == null ? ["iam"] : []

    content {
      type = authentication_mode.value
    }
  }

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [engine]
  }
}

resource "aws_elasticache_user" "default" {
  count = local.create_user_group && var.engine == "redis" ? 1 : 0

  user_id              = "${local.cluster_name}-default"
  user_name            = "default"
  engine               = "redis"
  access_string        = "off ~keys* -@all +get"
  no_password_required = true
  tags                 = merge(local.tags, { Name = "${local.rendered_name}-default" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_elasticache_user_group" "this" {
  count = local.create_user_group ? 1 : 0

  user_group_id = local.cluster_name
  engine        = var.engine
  user_ids      = concat(aws_elasticache_user.default[*].user_id, [for user in values(aws_elasticache_user.this) : user.user_id])
  tags          = local.tags

  lifecycle {
    create_before_destroy = true
  }
}
