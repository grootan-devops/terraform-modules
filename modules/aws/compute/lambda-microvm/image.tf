resource "aws_lambdamicrovms_image" "this" {
  name                       = local.rendered_name
  description                = var.description
  base_image_arn             = "arn:${local.partition}:lambda:${local.region}:aws:microvm-image:${var.base_image.name}"
  base_image_version         = var.base_image.version
  build_role_arn             = local.own_build_role ? var.build_role.arn : one(module.build_role[*].arn)
  environment_variables      = length(var.environment_variables) > 0 ? var.environment_variables : null
  additional_os_capabilities = var.all_os_capabilities ? ["ALL"] : null
  egress_network_connectors  = try(var.network.for_build, false) ? [local.connector_arn] : null
  tags                       = local.tags

  code_artifact {
    uri = "s3://${var.code.bucket}/${var.code.key}"
  }

  cpu_configuration {
    architecture = "ARM_64"
  }

  depends_on = [module.build_role, module.log_group]
}
