resource "aws_elasticache_user" "this" {
  for_each = local.users

  # IAM authentication needs user_name equal to user_id.
  user_id       = local.user_ids[each.key]
  user_name     = local.user_ids[each.key]
  engine        = "valkey"
  access_string = each.value.access_string

  authentication_mode {
    type = "iam"
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

# A Valkey user group needs no default user.
resource "aws_elasticache_user_group" "this" {
  count = length(local.users) > 0 ? 1 : 0

  user_group_id = local.id
  engine        = "valkey"
  user_ids      = [for key in sort(keys(aws_elasticache_user.this)) : aws_elasticache_user.this[key].user_id]

  tags = local.tags
}
