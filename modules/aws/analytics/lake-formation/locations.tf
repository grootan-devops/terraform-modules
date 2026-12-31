resource "terraform_data" "location" {
  input = {
    account_id = data.aws_caller_identity.current.account_id
    region     = data.aws_region.current.region
  }

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output.region == data.aws_region.current.region && self.output.account_id == data.aws_caller_identity.current.account_id
      error_message = "This call was made in ${self.output.region} of account ${self.output.account_id}, and the provider now works in ${data.aws_region.current.region} of ${data.aws_caller_identity.current.account_id}. Use the old provider, or make another module call."
    }
  }
}

module "location_role" {
  source = "../../security/iam/role"
  count  = length(var.locations) > 0 && var.location_role.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-lake-formation-locations-${local.region}"
  description              = "Lets Lake Formation read and write the locations of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["lakeformation.amazonaws.com"]
  trust_conditions         = { "lakeformation.amazonaws.com" = { source_accounts = [local.account_id] } }
  managed_policy_arns      = var.location_role.managed_policy_arns
  permissions_boundary_arn = var.location_role.permissions_boundary_arn

  inline_policies = {
    use-locations = { statements = local.location_statements }
  }
}

resource "aws_lakeformation_resource" "this" {
  for_each = var.locations

  arn                   = each.value.prefix == "" ? each.value.bucket_arn : "${each.value.bucket_arn}/${trimsuffix(each.value.prefix, "/")}"
  role_arn              = local.location_role_arn
  hybrid_access_enabled = each.value.hybrid

  depends_on = [module.location_role]
}

resource "aws_lakeformation_permissions" "creators" {
  for_each = local.creators

  principal   = each.value.principal
  permissions = ["DATA_LOCATION_ACCESS"]

  data_location {
    arn        = aws_lakeformation_resource.this[each.value.location].arn
    catalog_id = local.account_id
  }

  depends_on = [terraform_data.principals]
}
