resource "aws_opensearch_vpc_endpoint" "this" {
  for_each = { for label, endpoint in var.opensearch_endpoints : label => endpoint if local.opensearch_kinds[label] == "es" }

  domain_arn = each.value.arn

  vpc_options {
    subnet_ids         = local.data_endpoint_subnets[each.key]
    security_group_ids = local.data_endpoint_groups[each.key]
  }
}

resource "aws_osis_pipeline_endpoint" "this" {
  for_each = { for label, endpoint in var.opensearch_endpoints : label => endpoint if local.opensearch_kinds[label] == "osis" }

  pipeline_arn = each.value.arn

  vpc_options {
    subnet_ids         = local.data_endpoint_subnets[each.key]
    security_group_ids = local.data_endpoint_groups[each.key]
  }
}

resource "aws_redshift_subnet_group" "this" {
  for_each = var.redshift_endpoints

  name        = "${local.rendered_name}-${each.key}"
  description = "Subnets of the endpoint ${local.rendered_name}-${each.key}."
  subnet_ids  = local.data_endpoint_subnets[each.key]
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_redshift_endpoint_access" "this" {
  for_each = var.redshift_endpoints

  endpoint_name          = local.redshift_endpoint_names[each.key]
  cluster_identifier     = each.value.cluster_name
  resource_owner         = each.value.account_id
  subnet_group_name      = aws_redshift_subnet_group.this[each.key].name
  vpc_security_group_ids = local.data_endpoint_groups[each.key]
}
