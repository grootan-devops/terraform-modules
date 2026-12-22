locals {
  # Each OU's Name tag is its own name; the other three mandatory tags are shared.
  base_tags = {
    Application = var.application
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}
