locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Resources are for_each over toggles, so each is either one instance or none.
  # one() returns the instance or null, which gives the primary outputs one source.
  domain   = one(values(aws_sagemaker_domain.this))
  endpoint = one(values(aws_sagemaker_endpoint.this))

  endpoint_name        = local.rendered_name
  model_name           = "${local.rendered_name}-model"
  endpoint_config_name = "${local.rendered_name}-config"

  alarm_defaults = {
    endpoint_5xx           = 0
    endpoint_model_latency = 60000000
  }

  # Endpoint alarms key on the endpoint name and the single production variant.
  alarm_definitions = {
    endpoint_5xx = {
      description         = "Endpoint ${local.endpoint_name} returned 5XX errors. Check the container logs in /aws/sagemaker/Endpoints/${local.endpoint_name} and the model's health."
      namespace           = "AWS/SageMaker"
      metric_name         = "Invocation5XXErrors"
      statistic           = "Sum"
      comparison_operator = "GreaterThanThreshold"
      evaluation_periods  = 1
      period              = 300
      treat_missing_data  = "notBreaching"
      dimensions = {
        EndpointName = local.endpoint_name
        VariantName  = "AllTraffic"
      }
    }
    endpoint_model_latency = {
      description         = "Endpoint ${local.endpoint_name} model latency is above the threshold (microseconds). Check instance size, instance count and the model's inference time."
      namespace           = "AWS/SageMaker"
      metric_name         = "ModelLatency"
      statistic           = "Average"
      comparison_operator = "GreaterThanThreshold"
      evaluation_periods  = 3
      period              = 300
      treat_missing_data  = "notBreaching"
      dimensions = {
        EndpointName = local.endpoint_name
        VariantName  = "AllTraffic"
      }
    }
  }

  alarms = !var.alarms.create ? {} : {
    for key, definition in local.alarm_definitions : key => merge(definition, {
      threshold = lookup(var.alarms.thresholds, key, local.alarm_defaults[key])
    }) if !contains(var.alarms.disabled, key)
  }
}
