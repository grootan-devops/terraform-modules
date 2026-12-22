locals {
  governance_tags = {
    Application = var.application
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  # Every object is named <application>-<environment>-<key>.
  names = {
    scopes      = { for key, v in var.scopes : key => "${var.application}-${var.environment}-${key}" }
    rules       = { for key, v in var.rules : key => "${var.application}-${var.environment}-${key}" }
    templates   = { for key, v in var.templates : key => "${var.application}-${var.environment}-${key}" }
    policies    = { for key, v in var.policies : key => "${var.application}-${var.environment}-${key}" }
    deployments = { for key, v in var.deployments : key => "${var.application}-${var.environment}-${key}" }
  }
}
