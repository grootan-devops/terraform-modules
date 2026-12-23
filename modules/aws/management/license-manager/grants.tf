resource "aws_licensemanager_grant" "this" {
  for_each = var.grants

  name               = "${local.rendered_name}-${each.key}"
  license_arn        = each.value.license_arn
  principal          = can(regex("^[0-9]{12}$", each.value.share_with)) ? "arn:${data.aws_partition.current.partition}:iam::${each.value.share_with}:root" : each.value.share_with
  allowed_operations = each.value.allowed_operations
}

resource "aws_licensemanager_grant_accepter" "this" {
  for_each = var.accept_grants

  grant_arn = each.value
}
