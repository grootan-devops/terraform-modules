resource "aws_elasticache_user" "this" {
  for_each = var.access.users

  # IAM authentication needs user_name equal to user_id.
  user_id       = local.user_ids[each.key]
  user_name     = local.user_ids[each.key]
  engine        = "valkey"
  access_string = each.value.access_string

  # Write-only: the password never reaches plan or state. IAM users have no user_passwords key (validated).
  passwords_wo         = lookup(var.user_passwords, each.key, null)
  passwords_wo_version = each.value.authentication == "password" ? each.value.password_version : null

  dynamic "authentication_mode" {
    for_each = each.value.authentication == "iam" ? ["iam"] : []

    content {
      type = authentication_mode.value
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

# AWS allows one user group per replication group; a Valkey group needs no default user.
resource "aws_elasticache_user_group" "this" {
  count = var.access.user_group_id == null ? 1 : 0

  user_group_id = local.id
  engine        = "valkey"
  user_ids      = [for key in sort(keys(aws_elasticache_user.this)) : aws_elasticache_user.this[key].user_id]

  tags = local.tags
}
