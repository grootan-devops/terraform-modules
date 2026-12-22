terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in us-east-1 with the key policy statements from the module README (KP1 for the deploy role, KP2 for /aws/neptune/social-dev-graph/*)."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs in at least two AZs of one VPC, keyed by a stable label."
  type        = map(string)
}

variable "graph_security_group_id" {
  description = "Caller-owned security group that allows port 8182 from the application only."
  type        = string
}

# Neptune Serverless (1 to 16 NCUs), a writer and a reader in two AZs, IAM auth, audit logs exported
# to an encrypted log group, 7-day backups, final snapshot and deletion protection.
module "neptune" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application = "social"
  environment = "dev"
  name        = "graph"
  kms_key_arn = var.kms_key_arn

  network = {
    subnets            = var.private_subnet_ids
    security_group_ids = [var.graph_security_group_id]
  }

  database = { engine_version = "1.4.5.0" }
}

output "endpoint" {
  description = "Writer endpoint."
  value       = module.neptune.endpoint
}

output "consumer_policy_json" {
  description = "Read and write identity policies to attach to application roles."
  value       = module.neptune.consumer_policy_json
}
