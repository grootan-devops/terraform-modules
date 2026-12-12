terraform {
  # Baseline per module-standard section 6. This module uses no ephemeral inputs and no
  # write-only (_wo) arguments, so the floor stays at 1.9.0 (validations that compare one
  # input against another need 1.9.0).
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # Minimum bound only, no upper bound (module-contract "Version constraints").
      version = ">= 6.0.0"
    }
  }
}
