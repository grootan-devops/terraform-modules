data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_vpc_endpoint_service" "this" {
  for_each = { for key, endpoint in var.endpoints : key => endpoint if endpoint.type == "Interface" }

  service_name    = local.service_names[each.key]
  service_type    = "Interface"
  service_regions = each.value.service_region == null ? null : [each.value.service_region]
}
