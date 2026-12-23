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

provider "aws" {
  alias  = "workload"
  region = "us-west-2"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  autoscaling_role_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ebs"
  description = "Default key for EBS volumes."

  key_user_arns   = { autoscaling = local.autoscaling_role_arn }
  grant_user_arns = { autoscaling = local.autoscaling_role_arn }
}

module "ec2_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2-account-settings?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ec2"

  vpc_block_public_access = "block-ingress"

  ebs_encryption_by_default = true
  encryption                = "customer_key"
  kms_key_arn               = module.kms.arn

  ebs_snapshot_block_public_access = "block-all-sharing"
  ami_block_public_access          = "block-new-sharing"

  instance_metadata_defaults = {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    http_endpoint               = "enabled"
    instance_metadata_tags      = "disabled"
  }

  serial_console_access = false
}

module "ec2_account_settings_workload" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2-account-settings?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "ec2"

  encryption = "aws_key"
}
