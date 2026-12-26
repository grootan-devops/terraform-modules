module "public_names" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "company"
  type          = "public"
  domain_name   = var.parent_zone.name
  existing_zone = { id = var.parent_zone.id }

  # Each account owns the names below its own domain. A mistake in dev never touches a name of prod.
  records = {
    for account, zone in var.account_zones : account => {
      description = "The names of ${account} are in the account ${account}"
      name        = zone.name
      type        = "NS"
      ttl         = 3600
      values      = zone.name_servers
    }
  }
}

module "internal_names" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "internal"
  type          = "private"
  domain_name   = var.internal_zone.name
  existing_zone = { id = var.internal_zone.id }

  records = {
    office = { description = "Program of the back office, in the account prod", name = "office", type = "A", values = [var.office_address] }
  }
}
