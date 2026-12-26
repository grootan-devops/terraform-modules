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
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "images"
  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-image-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "image-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "docker_hub_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "docker-hub"
  secret_name = "ecr-pullthroughcache/docker-hub"
  kms_key_arn = module.kms.arn
}

module "registry" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecr?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "registry"
  scanning      = { type = "BASIC", scan_on_push = ["*"] }
  blob_mounting = true

  replication = {
    spare = { regions = ["us-east-1"], prefixes = ["shop-prod-"] }
  }
}

module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "images"
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn
  tags        = { Team = "platform" }

  defaults = {
    immutable_tags             = true
    changeable_tags            = ["latest"]
    delete_untagged_after_days = 7
    keep_last                  = 50
    pull_from                  = ["444455556666"]
  }

  repositories = {
    api = {}
    web = { keep_last = 20 }
    worker = {
      archive_unused_after_days    = 90
      delete_archived_after_days   = 180
      pull_from_lambda_in_accounts = ["111122223333", "444455556666"]
    }
    preview = {
      immutable_tags             = false
      changeable_tags            = []
      delete_untagged_after_days = 1
      pull_from                  = []
      force_delete               = true
      tags                       = { Purpose = "pull-requests" }
    }
    base = { repository_name = "base/node", pull_from_organization_ids = ["o-abcdefghij"] }
    nginx = {
      repository_name = "docker-hub/library/nginx"
      immutable_tags  = false
      lifecycle_policy_json = jsonencode({
        rules = [{
          rulePriority = 1
          description  = "Delete copies that nobody pulled for a month"
          selection    = { tagStatus = "any", countType = "sinceImagePulled", countUnit = "days", countNumber = 30 }
          action       = { type = "expire" }
        }]
      })
    }
  }

  public_defaults = {
    architectures     = ["x86-64", "ARM 64"]
    operating_systems = ["Linux"]
  }

  public_repositories = {
    cli = {
      description = "Command line tool of the shop"
      about       = "# Shop CLI"
      usage       = "docker run public.ecr.aws/example/shop-images-cli"
    }
    sdk = { description = "Build image for partners", architectures = ["x86-64"] }
  }

  pull_through_cache = {
    docker-hub = { upstream = "docker-hub", secret_arn = module.docker_hub_login.arn }
    kubernetes = { upstream = "kubernetes" }
  }

  alerts = {
    findings = { sns_topic_arn = module.alerts.arn, events = ["critical_findings"] }
    deleted  = { sns_topic_arn = module.alerts.arn, events = ["image_deleted"], enabled = false }
  }
}

module "pipeline_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "pipeline"
  trusted_oidc = {
    github = {
      provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
      subjects     = ["repo:example/shop:ref:refs/heads/main"]
    }
  }

  inline_policies = {
    push-api = { json = module.ecr.push_policy_json["api"] }
  }
}
