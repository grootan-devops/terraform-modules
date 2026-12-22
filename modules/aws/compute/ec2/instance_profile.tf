# One role per profile. The profile is named after the rendered name, not the role, so an existing role
# that already has a same-named profile (the console creates one) does not collide.
resource "aws_iam_instance_profile" "this" {
  name = local.rendered_name
  path = var.instance_profile.path
  role = local.role_name

  tags = local.tags
}
