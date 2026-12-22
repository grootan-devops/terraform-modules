#trivy:ignore:AWS-0143
resource "aws_iam_user" "this" {
  name                 = local.user_name
  path                 = var.path
  permissions_boundary = var.permissions_boundary_arn
  force_destroy        = var.force_destroy
  tags                 = local.tags

  lifecycle {
    precondition {
      condition     = var.permissions_boundary_arn == null ? true : split(":", var.permissions_boundary_arn)[1] == data.aws_partition.current.partition
      error_message = "permissions_boundary_arn ${coalesce(var.permissions_boundary_arn, "null")} must be in the current partition ${data.aws_partition.current.partition}."
    }
  }
}

resource "aws_iam_user_group_membership" "this" {
  count = length(var.groups) > 0 ? 1 : 0

  user   = aws_iam_user.this.name
  groups = var.groups
}
