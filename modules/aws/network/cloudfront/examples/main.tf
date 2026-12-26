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

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "site-files"
  encryption  = "aws_key"

  policy_statements = {
    CloudFront = {
      actions           = ["s3:GetObject"]
      resource_suffixes = ["/*"]
      principals        = [{ type = "Service", identifiers = ["cloudfront.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceArn", values = [module.site.arn] }]
    }
  }
}

module "certificate" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "site"
  domain_name = "www.example.com"
  zone_id     = "Z0123456789ABCDEFGHIJ"
}

module "kms" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "site"
  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/cloudfront/shop-prod-*"] }]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "waf" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "site"
  scope       = "cloudfront"
}

module "alerts" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "site-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "site" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application     = "shop"
  environment     = "prod"
  name            = "site"
  domain_names    = ["www.example.com"]
  certificate_arn = module.certificate.arn
  web_acl_arn     = module.waf.arn
  single_page_app = true

  origins = {
    files = { type = "s3", domain_name = module.files.bucket_regional_domain_name }
    api   = { type = "private", domain_name = "api.example.com", arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-prod-api/0123456789abcdef" }
    price = { type = "lambda", domain_name = "abcdefghij0123456789.lambda-url.eu-west-1.on.aws", function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:prices" }
  }

  default_behavior = { origin = "files", response_headers = "site", functions = { request = "redirects" } }

  behaviors = [
    { path = "/api/*", origin = "api" },
    { path = "/prices", origin = "price", methods = "read", cache = "short" },
  ]

  cache_policies = {
    short = { default_seconds = 60, max_seconds = 300, query_strings = ["product"] }
  }

  response_headers_policies = {
    site = { content_security_policy = "default-src 'self'", frames = "DENY", hsts_subdomains = true }
  }

  key_value_stores = {
    moved = { comment = "Old address to new address", values = { "/sale" = "/offers" } }
  }

  functions = {
    redirects = {
      key_value_store = "moved"
      code            = <<-JS
        import cf from 'cloudfront';
        const moved = cf.kvs();
        async function handler(event) {
          const request = event.request;
          if (await moved.exists(request.uri)) {
            return { statusCode: 301, headers: { location: { value: await moved.get(request.uri) } } };
          }
          return request;
        }
      JS
    }
  }

  logs        = { create = true, retention_in_days = 3 }
  kms_key_arn = module.kms.arn
  alarms      = { create = true, sns_topic_arn = module.alerts.arn }
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "public"
  domain_name = "example.com"
  type        = "public"

  records = {
    www  = { description = "The shop", name = "www", type = "A", alias = { name = module.site.domain_name, zone_id = module.site.hosted_zone_id } }
    www6 = { description = "The shop over IPv6", name = "www", type = "AAAA", alias = { name = module.site.domain_name, zone_id = module.site.hosted_zone_id } }
  }
}
