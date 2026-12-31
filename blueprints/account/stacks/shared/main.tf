locals {
  issuers = {
    github = { url = "https://token.actions.githubusercontent.com" }
    gitlab = { url = "https://gitlab.com" }
  }
  used_issuers = toset([for pipeline in values(var.pipelines) : pipeline.issuer])

  outside_programs = merge([
    for group, item in var.outside_programs : { for program in item.programs : "${group}/${program}" => { group = group, name = program } }
  ]...)
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  count     = var.domain_name == null ? 0 : 1
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = var.application
  environment = var.environment
  name        = "main"
  type        = "public"
  domain_name = var.domain_name
}

module "images_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  count  = length(var.images) == 0 ? 0 : 1

  application = var.application
  environment = var.environment
  name        = "images"
}

module "images" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"
  count  = length(var.images) == 0 ? 0 : 1

  application  = var.application
  environment  = var.environment
  name         = "images"
  kms_key_arn  = module.images_key[0].arn
  repositories = { for name in var.images : replace(name, "/", "-") => { repository_name = name } }
  defaults     = { keep_last = 50, pull_from = var.image_reader_account_ids }
}

module "pipeline_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"
  count  = length(var.pipelines) == 0 ? 0 : 1

  application    = var.application
  environment    = var.environment
  name           = "pipelines"
  oidc_providers = { for name in local.used_issuers : name => local.issuers[name] }
}

module "pipeline_role" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  for_each = var.pipelines

  application         = var.application
  environment         = var.environment
  name                = "pipeline-${each.key}"
  description         = "For the pipeline ${each.key}."
  managed_policy_arns = each.value.managed_policy_arns

  trusted_oidc = {
    pipeline = {
      provider_arn = module.pipeline_login[0].oidc_provider_arns[each.value.issuer]
      subjects     = each.value.subjects
    }
  }
}

# Programs outside AWS that cannot use a role. Nobody makes a key here: it would be in the state.
module "outside_group" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/group?ref=<version>"
  for_each = var.outside_programs

  application = var.application
  environment = var.environment
  name        = "outside-${each.key}"

  inline_policies = {
    rights = {
      statements = merge(each.value.allow, {
        # A stolen key is then of no use anywhere else.
        OnlyFromTheseRanges = {
          effect    = "Deny"
          actions   = ["*"]
          resources = ["*"]
          conditions = [
            { test = "NotIpAddress", variable = "aws:SourceIp", values = each.value.from_ranges },
            { test = "Bool", variable = "aws:ViaAWSService", values = ["false"] },
          ]
        }
      })
    }
  }
}

module "outside_program" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/user?ref=<version>"
  for_each = local.outside_programs

  application = var.application
  environment = var.environment
  name        = "outside-${each.value.name}"
  groups      = [module.outside_group[each.value.group].id]
}

module "licenses" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"
  count  = length(var.licenses) == 0 ? 0 : 1

  application = var.application
  environment = var.environment
  name        = "licenses"

  licenses = {
    for label, license in var.licenses : label => {
      counting_type = license.counting_type
      count         = license.count
      rules         = license.rules
      resource_arns = license.image_arns
    }
  }
}
