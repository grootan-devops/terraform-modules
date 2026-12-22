resource "aws_sagemaker_model" "this" {
  for_each = var.endpoint.create ? { this = true } : {}

  name                     = local.model_name
  execution_role_arn       = var.endpoint.execution_role_arn
  enable_network_isolation = var.endpoint.enable_network_isolation

  primary_container {
    image          = var.endpoint.model.image_uri
    model_data_url = var.endpoint.model.model_data_url
    environment    = var.endpoint.model.environment
  }

  vpc_config {
    subnets            = var.network.subnet_ids
    security_group_ids = var.network.security_group_ids
  }

  tags = local.tags
}

resource "aws_sagemaker_endpoint_configuration" "this" {
  for_each = var.endpoint.create ? { this = true } : {}

  name        = local.endpoint_config_name
  kms_key_arn = var.kms_key_arn

  production_variants {
    variant_name           = "AllTraffic"
    model_name             = aws_sagemaker_model.this["this"].name
    initial_instance_count = var.endpoint.instance_count
    instance_type          = var.endpoint.instance_type
    initial_variant_weight = 1
  }

  tags = local.tags
}

resource "aws_sagemaker_endpoint" "this" {
  for_each = var.endpoint.create ? { this = true } : {}

  name                 = local.endpoint_name
  endpoint_config_name = aws_sagemaker_endpoint_configuration.this["this"].name

  tags = local.tags
}
