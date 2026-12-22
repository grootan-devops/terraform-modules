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

provider "aws" {
  alias  = "replica"
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  application = "orders"
  environment = "dev"
  name        = "api"

  # KP2: the role that applies Terraform. It exists before this stack, so the key policy never
  # reads an output of the repository (no cycle, no IAM eventual-consistency risk).
  deployer_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/orders-dev-deployer"

  # The repository ARN is deterministic, so a caller can scope kms:EncryptionContext:aws:ecr:arn
  # without reading the module's outputs.
  repository_arn = "arn:${data.aws_partition.current.partition}:ecr:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:repository/${local.application}-${local.environment}-${local.name}"
}

module "kms" {
  source = "../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = local.application
  environment = local.environment
  name        = "images"

  # KP2: kms:CreateGrant (with kms:GrantIsForAWSResource) and kms:DescribeKey for the deployer.
  # KP3 (kms:RetireGrant) goes in the deployer's own IAM policy, outside this stack.
  grant_user_arns = { deployer = local.deployer_arn }
  key_user_arns   = { deployer = local.deployer_arn }
}

module "puller" {
  source = "../../../../../security/iam/role"

  application      = local.application
  environment      = local.environment
  name             = "api-task-execution"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { ecr-pull = module.ecr.pull_policy_json }
}

module "pusher" {
  source = "../../../../../security/iam/role"

  application      = local.application
  environment      = local.environment
  name             = "image-builder"
  trusted_services = ["codebuild.amazonaws.com"]
  inline_policies  = { ecr-push = module.ecr.push_policy_json }
}

module "ecr" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = local.name
  kms_key_arn = module.kms.arn

  pull_principal_arns = [module.puller.arn]
  push_principal_arns = [module.pusher.arn]
}

output "key_arn" {
  description = "Key created by security/kms."
  value       = module.kms.arn
}

output "repository_arn_for_key_policy" {
  description = "Repository ARN a caller puts in the kms:EncryptionContext:aws:ecr:arn condition."
  value       = local.repository_arn
}

output "ecr" {
  description = "ECR module outputs the composition checks."
  value = {
    name             = module.ecr.name
    arn              = module.ecr.arn
    repository_url   = module.ecr.repository_url
    kms_key_arn      = module.ecr.kms_key_arn
    pull_policy_json = module.ecr.pull_policy_json
    push_policy_json = module.ecr.push_policy_json
  }
}

output "role_arns" {
  description = "Puller and pusher role ARNs passed to the repository policy."
  value = {
    puller = module.puller.arn
    pusher = module.pusher.arn
  }
}
