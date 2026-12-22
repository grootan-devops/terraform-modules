module "role" {
  source = "../../security/iam/role"

  application = var.application
  environment = var.environment
  name        = "${var.name}-exec"
  tags        = var.tags
  description = "Execution role of Lambda function ${local.function_name}"

  trusted_services         = local.role_trusted_services
  inline_policies          = { for name, policy in local.inline_policies : name => { json = policy } }
  managed_policy_arns      = values(var.role.managed_policy_arns)
  permissions_boundary_arn = var.permissions_boundary_arn
}

# Changes when the role is re-created; the function is replaced with it so Lambda renews its KMS
# grant for the new role.
resource "terraform_data" "role_identity" {
  input = module.role.unique_id
}
