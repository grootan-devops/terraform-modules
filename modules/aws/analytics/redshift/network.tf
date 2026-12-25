resource "aws_redshiftserverless_endpoint_access" "this" {
  for_each = local.is_cluster ? {} : var.endpoints

  endpoint_name          = local.endpoint_names[each.key]
  workgroup_name         = aws_redshiftserverless_workgroup.this[0].workgroup_name
  subnet_ids             = each.value.subnet_ids
  vpc_security_group_ids = each.value.security_group_ids
}

resource "aws_redshiftserverless_custom_domain_association" "this" {
  count = local.serverless.custom_domain == null ? 0 : 1

  workgroup_name                = aws_redshiftserverless_workgroup.this[0].workgroup_name
  custom_domain_name            = local.serverless.custom_domain.name
  custom_domain_certificate_arn = local.serverless.custom_domain.certificate_arn
}

resource "aws_redshift_subnet_group" "endpoint" {
  for_each = local.is_cluster ? var.endpoints : {}

  name        = "${local.warehouse_name}-${each.key}"
  description = "Subnets of the entrance ${each.key} to the Redshift cluster ${local.warehouse_name}"
  subnet_ids  = each.value.subnet_ids
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_redshift_endpoint_access" "this" {
  for_each = local.is_cluster ? var.endpoints : {}

  endpoint_name          = local.endpoint_names[each.key]
  cluster_identifier     = aws_redshift_cluster.this[0].cluster_identifier
  subnet_group_name      = aws_redshift_subnet_group.endpoint[each.key].name
  vpc_security_group_ids = each.value.security_group_ids
}

resource "aws_redshift_endpoint_authorization" "this" {
  for_each = local.cluster.endpoint_accounts

  account            = each.value.account_id
  cluster_identifier = aws_redshift_cluster.this[0].cluster_identifier
  vpc_ids            = length(each.value.vpc_ids) > 0 ? each.value.vpc_ids : null
}
