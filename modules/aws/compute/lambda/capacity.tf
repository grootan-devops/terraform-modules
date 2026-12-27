module "operator_role" {
  source = "../../security/iam/role"
  count  = var.capacity_provider == null ? 0 : var.capacity_provider.create == null ? 0 : 1

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-lambda-servers-${terraform_data.region.output}"
  description              = "Lets Lambda start and stop the servers of ${local.name}."
  trusted_services         = ["lambda.amazonaws.com"]
  managed_policy_arns      = ["${local.aws_policy}/AWSLambdaManagedEC2ResourceOperator"]
}

module "capacity_log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.capacity_provider == null ? 0 : var.capacity_provider.create == null ? 0 : 1

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-lambda-servers"
  tags              = var.tags
  log_group_name    = "/aws/lambda/capacity-provider/${local.name}"
  encryption        = var.encryption
  kms_key_arn       = local.kms_key_arn
  retention_in_days = var.logs.retention_in_days
  log_group_class   = var.logs.infrequent ? "INFREQUENT_ACCESS" : "STANDARD"
}

resource "aws_lambda_capacity_provider" "this" {
  count = var.capacity_provider == null ? 0 : var.capacity_provider.create == null ? 0 : 1

  name        = local.name
  kms_key_arn = local.kms_key_arn
  tags        = local.tags

  instance_requirements = [{
    architectures           = [var.architecture]
    allowed_instance_types  = length(var.capacity_provider.create.instance_types) == 0 ? null : var.capacity_provider.create.instance_types
    excluded_instance_types = length(var.capacity_provider.create.excluded_instance_types) == 0 ? null : var.capacity_provider.create.excluded_instance_types
  }]

  capacity_provider_scaling_config = [{
    max_vcpu_count = var.capacity_provider.create.max_vcpus
    scaling_mode   = var.capacity_provider.create.cpu_target == null ? "Auto" : "Manual"
    scaling_policies = var.capacity_provider.create.cpu_target == null ? null : [{
      predefined_metric_type = "LambdaCapacityProviderAverageCPUUtilization"
      target_value           = var.capacity_provider.create.cpu_target
    }]
  }]

  permissions_config {
    capacity_provider_operator_role_arn = module.operator_role[0].arn
  }

  vpc_config {
    subnet_ids         = var.capacity_provider.create.subnet_ids
    security_group_ids = var.capacity_provider.create.security_group_ids
  }

  depends_on = [module.operator_role, module.capacity_log_group]
}

resource "aws_lambda_function_scaling_config" "this" {
  count = try(var.capacity_provider.min_copies, null) == null ? 0 : 1

  function_name = local.function.function_name
  qualifier     = "$LATEST.PUBLISHED"

  function_scaling_config {
    min_execution_environments = var.capacity_provider.min_copies
    max_execution_environments = var.capacity_provider.max_copies
  }
}
