resource "aws_ssoadmin_instance_access_control_attributes" "this" {
  count = length(var.access_control_attributes) > 0 ? 1 : 0

  instance_arn = local.instance_arn

  dynamic "attribute" {
    for_each = var.access_control_attributes

    content {
      key = attribute.key

      value {
        source = ["$${path:${attribute.value}}"]
      }
    }
  }
}

resource "aws_ssoadmin_region" "this" {
  for_each = var.additional_regions

  instance_arn = local.instance_arn
  region_name  = each.value
}
