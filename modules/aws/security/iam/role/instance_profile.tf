resource "aws_iam_instance_profile" "this" {
  count = var.create_instance_profile ? 1 : 0

  name = aws_iam_role.this.name
  path = var.path
  role = aws_iam_role.this.name
  tags = local.tags
}
