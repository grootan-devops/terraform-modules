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
      conditions        = [{ test = "StringEquals", variable = "aws:SourceArn", values = [module.site.arn, module.portals.arn] }]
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

module "requests" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "site-requests"
  kms_key_arn = module.kms.arn
}

module "site" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application      = "shop"
  environment      = "prod"
  name             = "site"
  tags             = { Team = "web" }
  comment          = "The shop"
  enabled          = true
  domain_names     = ["www.example.com"]
  certificate_arn  = module.certificate.arn
  minimum_tls      = "TLSv1.2_2025"
  web_acl_arn      = module.waf.arn
  single_page_app  = true
  index_file       = "index.html"
  edge_locations   = "all"
  http_version     = "http2and3"
  cache_tag_header = "cache-tag"
  keep_on_destroy  = false

  origins = {
    files = { type = "s3", domain_name = module.files.bucket_regional_domain_name }
    spare = { type = "s3", domain_name = "shop-prod-site-files-spare.s3.eu-central-1.amazonaws.com" }
    api   = { type = "private", domain_name = "api.example.com", arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-prod-api/0123456789abcdef" }
    price = { type = "lambda", domain_name = "abcdefghij0123456789.lambda-url.eu-west-1.on.aws", function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:prices" }
  }

  origin_groups = {
    files_or_spare = { first = "files", second = "spare" }
  }

  default_behavior = { origin = "files_or_spare", response_headers = "site", functions = { request = "redirects" } }

  behaviors = [
    { path = "/api/pay", origin = "api", methods = "all", field_encryption = "card", realtime_logs = "payments" },
    { path = "/api/*", origin = "api" },
    { path = "/prices", origin = "price", methods = "read", cache = "short", forward = "language" },
    { path = "/downloads/*", origin = "files", key_groups = ["downloads"] },
  ]

  public_keys = {
    app = <<-PEM
      -----BEGIN PUBLIC KEY-----
      MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEApzH9ceATe3dAnJCdt+qU
      QLxRSsuYXRS88WV+G8fnRMBdKPAC0NZ+bYYMvow0ZvJdSdukYW94mAevGmxFYt8l
      23V1iuQ0aCMVkvtj3sfeUrDK8xiql6EIjuIohIGlmkAT2/sRnGRP9fLuyK4/aI4h
      ROPxEfStFBQHtGJ99y1kDimx/uEvMCIFvsVuVTkyRnOwUaMcNcZtmLO4LDUKIPub
      oGf+VquBqh4JkOV+c9bGLz251XMs05lPDwlK+6Fmb67gauCXmfwuwJPL8Qb6WaGQ
      RAWiISsLi7QnGSTbKG2FW+eu561jSxysbhcyhhHTBQ7rtBDrPIdli0EGuDG18L/N
      aQIDAQAB
      -----END PUBLIC KEY-----
    PEM
  }

  key_groups       = { downloads = ["app"] }
  field_encryption = { card = { public_key = "app", fields = ["card_number"] } }
  error_pages      = { "503" = { page = "/maintenance.html", cache_seconds = 30 } }

  cache_policies = {
    short = { default_seconds = 60, max_seconds = 300, query_strings = ["product"] }
  }

  request_policies = {
    language = { headers = ["accept-language"], query_strings = ["product"] }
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

  logs          = { create = true, retention_in_days = 3 }
  encryption    = "customer_key"
  kms_key_arn   = module.kms.arn
  extra_metrics = true
  alarms        = { create = true, sns_topic_arn = module.alerts.arn }

  realtime_logs = {
    payments = { stream_arn = module.requests.arn, kms_key_arn = module.kms.arn, sample_percent = 100 }
  }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
}

module "docs_staging" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application  = "shop"
  environment  = "prod"
  name         = "docs-staging"
  staging      = true
  http_version = "http2"

  origins = {
    docs = { type = "web", domain_name = "docs-origin.example.com", path = "/next" }
  }
}

module "docs" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application     = "shop"
  environment     = "prod"
  name            = "docs"
  domain_names    = ["docs.example.com"]
  certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  http_version    = "http2"
  rollout         = { staging_domain_name = module.docs_staging.domain_name, percent = 5 }

  origins = {
    docs = { type = "web", domain_name = "docs-origin.example.com", path = "/current" }
  }
}

module "partners" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application         = "shop"
  environment         = "prod"
  name                = "partners"
  domain_names        = ["partners.example.com"]
  certificate_arn     = "arn:aws:acm:us-east-1:111122223333:certificate/2b3c4d5e-2b3c-4d5e-9f6a-2b3c4d5e6f7a"
  http_version        = "http2"
  countries           = { only = ["AT", "CH", "DE"] }
  client_certificates = { bucket = "shop-prod-partner-ca", key = "ca.pem" }

  origins = {
    api = { type = "private", domain_name = "api.example.com", vpc_origin = { id = module.site.vpc_origin_ids["api"] } }
  }

  key_value_stores = {
    blocked = { comment = "Serial numbers of certificates that must not get in" }
  }

  connection_function = {
    key_value_store = "blocked"
    code            = <<-JS
      import cf from 'cloudfront';
      const blocked = cf.kvs();
      async function connectionHandler(connection) {
        const serial = connection.clientCertificate.certificates.leaf.serialNumber;
        if (await blocked.exists(serial)) {
          connection.deny();
          return;
        }
        connection.allow();
      }
    JS
  }
}

module "fixed" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "fixed"
  static_ips  = { ip_count = 21 }
  ipv6        = false

  edge_locations = "all" # fixed addresses need it

  origins = {
    api = { type = "web", domain_name = "fixed-origin.example.com" }
  }
}

module "portals" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "portals"
  type        = "multi_tenant"

  origins = {
    files = { type = "s3", domain_name = module.files.bucket_regional_domain_name, path = "/portals/{{customer}}" }
  }

  tenant_parameters = {
    customer = { description = "Folder of the customer" }
  }

  connection_groups = {
    europe = { ipv6 = true }
  }

  tenants = {
    acme = {
      domains         = ["shop.acme.example.com"]
      certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/3c4d5e6f-3c4d-4e5f-8a7b-3c4d5e6f7a8b"
      parameters      = { customer = "acme" }
    }

    globex = {
      domains             = ["shop.globex.example.com"]
      managed_certificate = true
      connection_group    = "europe"
      only_countries      = ["DE", "FR"]
      parameters          = { customer = "globex" }
    }
  }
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
