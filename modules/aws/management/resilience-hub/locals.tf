locals {
  governance_tags = {
    Application = var.application
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  # Each policy's Name tag and policy name are <application>-<environment>-<key>.
  policy_names = {
    for key, policy in var.policies : key => "${var.application}-${var.environment}-${key}"
  }

  policy_tags = {
    for key, policy in var.policies : key => merge(var.tags, local.governance_tags, {
      Name = local.policy_names[key]
    })
  }
}
