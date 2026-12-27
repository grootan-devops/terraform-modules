module "organization" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/organization?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "company"

  trusted_services = [
    "backup.amazonaws.com", "cloudtrail.amazonaws.com", "ipam.amazonaws.com", "ram.amazonaws.com", "securitylake.amazonaws.com", "sso.amazonaws.com",
  ]

  organizational_units = ["infrastructure", "security", "workloads", "workloads/dev", "workloads/prod"]
  accounts = {
    network  = { email = var.account_emails["network"], ou = "infrastructure" }
    security = { email = var.account_emails["security"], ou = "security" }
    dev      = { email = var.account_emails["dev"], ou = "workloads/dev" }
    prod     = { email = var.account_emails["prod"], ou = "workloads/prod" }
  }

  policies = {
    company-rules = {
      description = "No account may leave, stop the recording, or work in another Region."
      ous         = ["infrastructure", "security", "workloads"]
      statements = {
        DenyLeaving = { actions = ["organizations:LeaveOrganization"] }
        DenyStoppingTheTrail = {
          actions = ["cloudtrail:StopLogging", "cloudtrail:DeleteTrail", "cloudtrail:UpdateTrail", "cloudtrail:PutEventSelectors"]
        }
        DenyOtherRegions = {
          not_actions = [
            "account:*", "budgets:*", "cloudfront:*", "globalaccelerator:*", "health:*", "iam:*", "organizations:*", "route53:*", "route53domains:*",
            "sts:*", "support:*", "waf:*",
          ]
          # us-east-1 has the services that exist once for the whole world, and us-west-2 those of the accelerator and the address for files.
          conditions = [{ test = "StringNotEquals", variable = "aws:RequestedRegion", values = distinct(concat(var.regions, ["us-east-1", "us-west-2"])) }]
        }
      }
    }
  }
}

module "sharing" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application                 = var.application
  environment                 = var.environment
  name                        = "company"
  enable_organization_sharing = true

  depends_on = [module.organization]
}

module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/backup?ref=<version>"

  application  = var.application
  environment  = var.environment
  name         = "company"
  services     = var.backup_services
  organization = { cross_account_backup = true }

  depends_on = [module.organization]
}

module "people" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-center?ref=<version>"
  count  = var.people_ready ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "people"

  groups = {
    platform  = { description = "Look after networks, accounts and security." }
    engineers = { description = "Build the shop." }
  }

  permission_sets = {
    Admin = {
      description         = "Everything, only for a short time."
      managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
    }
    Look = {
      description         = "Look at everything, change nothing."
      session_hours       = 8
      managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    }
    Build = {
      description         = "Daily work in dev, without rights on people and roles."
      session_hours       = 8
      managed_policy_arns = ["arn:aws:iam::aws:policy/PowerUserAccess"]
    }
  }

  accounts = module.organization.account_ids

  account_access = {
    platform-everywhere = { groups = ["platform"], permission_sets = ["Admin", "Look"], accounts = ["network", "security", "dev", "prod"] }
    engineers-in-dev    = { groups = ["engineers"], permission_sets = ["Build"], accounts = ["dev"] }
    engineers-in-prod   = { groups = ["engineers"], permission_sets = ["Look"], accounts = ["prod"] }
  }
}
