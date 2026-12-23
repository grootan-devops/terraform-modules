locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  store_id = one(concat(aws_verifiedpermissions_policy_store.this[*].id, aws_cloudcontrolapi_resource.store[*].id))

  grants = merge([
    for template_key, template in var.policy_templates : {
      for key, grant in template.grants : "${template_key}/${key}" => merge(grant, { template = template_key })
    }
  ]...)
}
