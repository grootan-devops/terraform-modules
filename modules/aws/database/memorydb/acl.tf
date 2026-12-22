# IAM authentication only: the provider stores passwords in state and has no write-only form, so the
# module never creates a password user.
resource "aws_memorydb_user" "this" {
  for_each = var.access.users

  user_name     = local.user_names[each.key]
  access_string = each.value.access_string

  authentication_mode {
    type = "iam"
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_memorydb_acl" "this" {
  count = var.access.acl_name == null ? 1 : 0

  name       = local.module_acl_name
  user_names = setunion([for key in sort(keys(aws_memorydb_user.this)) : aws_memorydb_user.this[key].user_name], var.access.existing_user_names)

  tags = merge(local.tags, { Name = "${local.rendered_name}-acl" })
}
