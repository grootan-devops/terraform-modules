data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
  admin_url  = "https://${var.domain_name}/admin/"
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "web"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    code = {
      service     = "lambda.amazonaws.com"
      actions     = ["kms:Decrypt"]
      source_arns = ["arn:${local.partition}:lambda:${local.region}:${local.account_id}:web-function/${local.base_name}-admin/revision/*"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/web/${local.base_name}-*"]
      }]
    }
  }
}

# A browser cannot sign requests for AWS, so the address is public. The role of the page may only write its logs: it reaches data
# only through the API, with the token of the person who signed in.
module "admin" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-web?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "admin"
  kms_key_arn = module.key.arn

  revisions = {
    current = {
      code    = { bucket = var.releases_bucket.name, key = var.admin_release }
      runtime = var.admin.runtime
      environment_variables = {
        PAGE_URL    = local.admin_url
        API_URL     = var.api_url
        ISSUER_URL  = var.login.issuer_url
        SIGN_IN_URL = "https://${var.login.sign_in_domain}.auth.${local.region}.amazoncognito.com"
        CLIENT_ID   = var.login.client_ids["admin"]
      }
    }
  }

  endpoints = {
    live = { public = true, max_environments = var.admin.max_copies, requests_per_second = var.admin.requests_per_second }
  }

  logs   = { create = true, retention_in_days = var.log_retention_in_days }
  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "website" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/hosting/amplify?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "website"
  description = "The website, and the way to the admin page."
  domains     = { (var.domain_name) = { subdomains = { "" = "main" } } }

  # The first rule that fits wins. The last one lets every address of a single-page app work.
  redirects = [
    { source = "/admin", target = "/admin/", status = "301" },
    { source = "/admin/<*>", target = "https://${module.admin.endpoint_domain_names["live"]}/admin/<*>", status = "200" },
    { source = "/<*>", target = "/index.html", status = "404-200" },
  ]

  custom_headers = yamlencode({
    customHeaders = [{
      pattern = "**"
      headers = [
        { key = "Strict-Transport-Security", value = "max-age=31536000" },
        { key = "X-Content-Type-Options", value = "nosniff" },
        { key = "X-Frame-Options", value = "DENY" },
        { key = "Referrer-Policy", value = "strict-origin-when-cross-origin" },
      ]
    }]
  })

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "pipeline_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  count  = length(var.pipeline_role_arns) == 0 ? 0 : 1

  application        = var.application
  environment        = var.environment
  name               = "website-pipeline-${local.region}"
  description        = "Releases the website and uploads the admin page."
  trusted_principals = { for label, arn in var.pipeline_role_arns : label => { arns = [arn] } }

  inline_policies = {
    deploy-website = { statements = module.website.deploy_statements }
    upload-admin   = { json = var.releases_bucket.writer_policy_json }
  }
}
