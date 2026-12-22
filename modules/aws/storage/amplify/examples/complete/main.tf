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

module "amplify" {
  source = "git::https://github.com/grootantech/terraform-modules.git//modules/aws/storage/amplify?ref=aws/amplify/v1.0.0"

  application = "core"
  environment = "prod"
  name        = "frontend"
  branches    = ["main", "preview"]

  custom_rules = [
    { source = "/<*>", target = "/index.html", status = "404-200" },
    { source = "https://old.example.com/<*>", target = "https://www.example.com/<*>", status = "301" },
  ]

  custom_headers = <<-YAML
    customHeaders:
      - pattern: '**'
        headers:
          - key: 'Strict-Transport-Security'
            value: 'max-age=31536000; includeSubDomains'
  YAML

  domain_associations = {
    "example.com" = {
      acm_certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
      sub_domains = {
        www     = { branch_name = "main", prefix = "www" }
        preview = { branch_name = "preview", prefix = "preview" }
      }
    }
  }

  tags = {
    Owner = "platform-team"
  }
}

output "app_arn" {
  value = module.amplify.arn
}
