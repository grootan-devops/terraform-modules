terraform {
  # 1.11.0: master_password_wo is a write-only argument fed by an ephemeral input variable.
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
      # aws.secondary manages the global.secondaries clusters. Each of those resources sets its own
      # region argument, so one configuration serves every secondary Region; callers without
      # secondaries pass aws.secondary = aws.
      configuration_aliases = [aws.secondary]
    }
  }
}
