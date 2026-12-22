#trivy:ignore:AWS-0123
resource "aws_iam_group" "this" {
  name = local.group_name
  path = var.path
}
