locals {
  # Parameter names are paths: /<application>/<environment>/<key>.
  parameter_prefix = "/${var.application}/${var.environment}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  parameter_names = merge(
    { for key, p in var.parameters : key => "${local.parameter_prefix}/${key}" },
    { for key, p in var.secure_parameters : key => "${local.parameter_prefix}/${key}" },
  )

  document_names = {
    for key, d in var.documents : key => "${var.application}-${var.environment}-${key}"
  }
}
