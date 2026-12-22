terraform {
  required_version = ">= 1.9.0"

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

# security/kms declares a replica provider alias; no replica key is created here.
provider "aws" {
  alias  = "replica"
  region = "us-east-1"
}

variable "deployer_role_arn" {
  description = "ARN of the role that applies Terraform. It needs kms:CreateGrant and kms:DescribeKey on the key (granted below) and kms:RetireGrant in its own IAM policy."
  type        = string
}

# The key the repository is encrypted with. The deployer gets kms:CreateGrant (for AWS resources
# only) and kms:DescribeKey; ECR then uses the grants it creates on the key.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = "orders"
  environment = "prod"
  name        = "images"

  grant_user_arns = { deployer = var.deployer_role_arn }
  key_user_arns   = { deployer = var.deployer_role_arn }
}

# ECS task execution role that pulls the image; it gets pull_policy_json as an inline policy.
module "task_execution_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "api-task-execution"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { ecr-pull = module.ecr.pull_policy_json }
}

# CodeBuild role that builds and pushes the image; it gets push_policy_json as an inline policy.
module "image_builder_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "image-builder"
  trusted_services = ["codebuild.amazonaws.com"]
  inline_policies  = { ecr-push = module.ecr.push_policy_json }
}

module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "api"
  kms_key_arn = module.kms.arn

  tags = { DataClassification = "internal" }

  # Every tag is immutable except the moving dev-* tags.
  repository = {
    image_tag_mutability            = "IMMUTABLE_WITH_EXCLUSION"
    image_tag_mutability_exclusions = ["dev-*"]
    force_delete                    = false
  }

  pull_principal_arns = [module.task_execution_role.arn]
  push_principal_arns = [module.image_builder_role.arn]

  # Rules are listed in any order; the module emits them by priority. Archived images cannot be
  # pulled until restored, so check the AWS lifecycle policy preview before adding an archive rule.
  lifecycle_policy = {
    rules = {
      expire_untagged = {
        priority     = 1
        description  = "Expire untagged images 7 days after push."
        tag_status   = "untagged"
        count_type   = "sinceImagePushed"
        count_number = 7
      }
      keep_releases = {
        priority     = 2
        description  = "Keep the 50 most recent release images."
        tag_status   = "tagged"
        tag_patterns = ["v*.*.*"]
        count_type   = "imageCountMoreThan"
        count_number = 50
      }
      expire_dev = {
        priority     = 3
        description  = "Expire dev images 30 days after push."
        tag_status   = "tagged"
        tag_prefixes = ["dev-"]
        count_type   = "sinceImagePushed"
        count_number = 30
      }
      archive_stale = {
        priority     = 4
        description  = "Archive images not pulled for 180 days."
        tag_status   = "any"
        count_type   = "sinceImagePulled"
        count_number = 180
        action       = "archive"
      }
      delete_archived = {
        priority     = 5
        description  = "Delete images archived for more than 365 days."
        tag_status   = "any"
        count_type   = "sinceImageTransitioned"
        count_number = 365
      }
    }
  }
}

output "repository_url" {
  description = "Image reference prefix for docker push and pull."
  value       = module.ecr.repository_url
}

output "repository_arn" {
  description = "Repository ARN."
  value       = module.ecr.arn
}

output "kms_key_arn" {
  description = "Key that encrypts the repository."
  value       = module.ecr.kms_key_arn
}
