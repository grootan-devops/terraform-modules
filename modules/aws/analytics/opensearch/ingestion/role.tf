resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "pipeline_role" {
  source = "../../../security/iam/role"
  count  = var.pipeline_role.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-opensearch-ingestion-pipeline-${terraform_data.region.output}"
  description              = "Lets the pipeline ${local.pipeline_name} read its source and write its sinks."
  tags                     = var.tags
  trusted_services         = ["osis-pipelines.amazonaws.com"]
  managed_policy_arns      = var.pipeline_role.managed_policy_arns
  permissions_boundary_arn = var.pipeline_role.permissions_boundary_arn

  inline_policies = { for name in ["run-pipeline"] : name => { statements = local.role_statements } if var.definition == null || length(var.access) > 0 || var.persistent_buffer && var.encryption == "customer_key" }
}
