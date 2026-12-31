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

locals {
  headers = yamlencode({
    customHeaders = [{
      pattern = "**"
      headers = [
        { key = "Strict-Transport-Security", value = "max-age=31536000; includeSubDomains" },
        { key = "X-Frame-Options", value = "DENY" },
        { key = "X-Content-Type-Options", value = "nosniff" },
      ]
    }]
  })
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "website"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "website-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "website" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/hosting/amplify?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "website"
  tags        = { Team = "web" }

  description      = "Website of the shop"
  custom_headers   = local.headers
  cache_by_cookies = false

  redirects = [
    { source = "https://example.com", target = "https://www.example.com", status = "301" },
    { source = "/old-shop/<*>", target = "/shop/<*>", status = "301" },
    { source = "/", target = "/de", status = "302", condition = "<DE>" },
    { source = "/api/<*>", target = "https://api.example.com/<*>", status = "200" },
    { source = "/<*>", target = "/index.html", status = "404-200" },
  ]

  branches = {
    main = {
      description     = "Live website"
      stage           = "PRODUCTION"
      display_name    = "live"
      skew_protection = true
      ttl_seconds     = 60
    }

    next = {
      description      = "The next version, to look at before it goes live"
      stage            = "BETA"
      performance_mode = false
    }
  }

  domains = {
    "example.com" = {
      subdomains            = { "" = "main", www = "main", next = "next" }
      wait_for_verification = true
    }

    "example.org" = {
      subdomains            = { www = "main" }
      certificate_arn       = "arn:aws:acm:us-east-1:111122223333:certificate/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
      wait_for_verification = false
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["client_errors"]
    thresholds    = { server_errors = 5, latency = 3, requests = 100000 }
  }
}

module "website_dev" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/hosting/amplify?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "website"

  custom_headers = local.headers
  redirects      = [{ source = "/<*>", target = "/index.html", status = "404-200" }]
  branches       = { main = { stage = "DEVELOPMENT" } }
  domains        = { "dev.example.com" = { subdomains = { "" = "main" } } }
}

module "deploy_role" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  for_each = { prod = module.website.deploy_statements, dev = module.website_dev.deploy_statements }

  application = "shop"
  environment = each.key
  name        = "website-deploy"
  description = "Lets GitHub Actions deploy the website to ${each.key}."

  trusted_oidc = {
    github = {
      provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
      subjects     = ["repo:example/shop-website:environment:${each.key}"]
    }
  }

  inline_policies = {
    deploy = { statements = each.value }
  }
}

output "app_ids" {
  description = "App of each environment, for the deployment."
  value       = { prod = module.website.id, dev = module.website_dev.id }
}

output "deploy_role_arns" {
  description = "Role of each environment, for the CI/CD."
  value       = { for environment, role in module.deploy_role : environment => role.arn }
}

output "dns_records" {
  description = "Records for example.org, whose zone is not in Route 53."
  value       = module.website.dns_records["example.org"]
}
