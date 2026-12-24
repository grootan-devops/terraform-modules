resource "aws_lambda_permission" "this" {
  for_each = { for label, function in var.functions : label => function if function.create_permission }

  statement_id  = "${local.rendered_name}-${each.key}"
  action        = "lambda:InvokeFunction"
  function_name = join(":", slice(split(":", each.value.arn), 0, 7))
  qualifier     = try(split(":", each.value.arn)[7], null)
  principal     = "apigateway.amazonaws.com"
  region        = split(":", each.value.arn)[3]
  source_arn    = "${aws_api_gateway_rest_api.this.execution_arn}/*"
}

resource "aws_apigatewayv2_vpc_link" "this" {
  for_each = { for label, link in var.vpc_links : label => link if link.existing == null }

  name               = "${local.rendered_name}-${each.key}"
  subnet_ids         = each.value.subnet_ids
  security_group_ids = each.value.security_group_ids
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    create_before_destroy = true
  }
}

module "role" {
  source = "../../../security/iam/role"
  count  = local.uses_role && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-rest-integration-${terraform_data.region.output}"
  description              = "Lets API Gateway call the AWS services behind ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["apigateway.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    call-services = { statements = merge(local.role_statements, local.key_statements, local.service_statements) }
  }
}
