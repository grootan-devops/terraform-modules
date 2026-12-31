resource "aws_memorydb_user" "this" {
  for_each = var.users

  user_name     = local.user_names[each.key]
  access_string = each.value.access_string
  tags          = merge(local.tags, { Name = local.user_names[each.key] })

  authentication_mode {
    type = "iam"
  }
}

resource "aws_memorydb_acl" "this" {
  name       = local.cluster_name
  user_names = setunion([for user in aws_memorydb_user.this : user.user_name], var.existing_users)
  tags       = merge(local.tags, { Name = local.cluster_name })
}
