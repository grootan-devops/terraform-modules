# Two addresses for the whole world. AWS brings each customer to the nearest Region that works.
module "accelerator" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/global-accelerator?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shop"

  listeners = {
    web = {
      port_ranges = [{ from_port = 80, to_port = 80 }, { from_port = 443, to_port = 443 }]
      endpoint_groups = {
        for region, load_balancer in var.load_balancers : region => {
          region                  = region
          traffic_dial_percentage = load_balancer.traffic_percentage
          endpoints               = { shop = { id = load_balancer.arn, client_ip_preservation = true } }
        }
      }
    }
  }
}

module "address" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "entrance"
  type          = "public"
  domain_name   = var.zone.name
  existing_zone = { id = var.zone.id }

  records = {
    shop = {
      description = "The shop, in both Regions"
      name        = ""
      type        = "A"
      alias       = { name = module.accelerator.dns_name, zone_id = module.accelerator.hosted_zone_id }
    }
  }
}
