# The map key is the permission set name (ForceNew). Renaming a key recreates the set and every
# assignment that uses it.
resource "aws_ssoadmin_permission_set" "this" {
  for_each = var.permission_sets

  instance_arn     = local.instance_arn
  name             = each.key
  description      = each.value.description
  session_duration = each.value.session_duration
  relay_state      = each.value.relay_state

  tags = local.permission_set_tags[each.key]
}
