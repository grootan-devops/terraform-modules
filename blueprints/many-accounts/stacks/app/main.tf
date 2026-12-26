data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "app"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    fargate = {
      service            = "fargate.amazonaws.com"
      actions            = ["kms:GenerateDataKeyWithoutPlaintext", "kms:CreateGrant"]
      encryption_context = { "aws:ecs:clusterAccount" = local.account_id, "aws:ecs:clusterName" = "${local.base_name}-app" }
      grant_operations   = ["Decrypt"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/ecs/*${local.base_name}-app/*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:aws-waf-logs-*",
        ]
      }]
    }
  }
}

module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "app"
  domain_name = var.domain_name

  # AWS wants the same record for this domain in every Region of an account, so only the first Region makes it.
  validation = var.first_region ? "dns" : "dns_elsewhere"
  zone_id    = var.first_region ? var.zone_id : null
}

module "access_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "access-logs"
  encryption    = "aws_key"
  log_delivery  = ["alb"]
  force_destroy = !var.protect
  retention     = { delete_after_days = var.log_retention_in_days }
}

# With the accelerator the load balancer has no public address: there is no way around the entrance.
#trivy:ignore:AWS-0053
module "load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "app"
  type                = "application"
  public              = !var.behind_accelerator
  vpc_id              = var.vpc_id
  subnet_ids          = var.subnet_ids[var.behind_accelerator ? "app" : "public"]
  security_group_ids  = [var.security_group_ids["load_balancer"]]
  certificate_arn     = module.certificate.arn
  deletion_protection = var.protect
  logs                = { access = { bucket = module.access_logs.ready.name } }

  target_groups = { web = { port = var.app_port, health_path = var.health_path, draining_seconds = 30 } }
  listeners     = { https = { port = 443, forward_to = "web" } }

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"

  application      = var.application
  environment      = var.environment
  name             = "app"
  association_arns = { load_balancer = module.load_balancer.arn }
  rate_limits      = { all = { limit = 2000 } }
  kms_key_arn      = module.key.arn
  logs             = { create = true, retention_in_days = var.log_retention_in_days }
  alarms           = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

# The image comes from the network account: what was tested in dev is what runs in prod.
module "app" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecs?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "app"
  kms_key_arn = module.key.arn

  network = { subnet_ids = var.subnet_ids["app"], security_group_ids = [var.security_group_ids["app"]] }
  cluster = { log_retention_in_days = var.log_retention_in_days }

  services = {
    web = {
      image        = var.image
      architecture = "arm64"
      port         = var.app_port
      vcpus        = var.service.vcpus
      memory_mib   = var.service.memory_mib
      copies       = { min = var.service.min_copies, max = var.service.max_copies }
      capacity     = var.service.spot ? { fargate_spot = {} } : { fargate = {} }
      volumes      = { tmp = {} }
      mounts       = { tmp = { path = "/tmp" } }
      logs         = { retention_in_days = var.log_retention_in_days }

      load_balancers = { main = { target_group_arn = module.load_balancer.target_group_arns["web"] } }

      environment_variables = merge(
        {
          CARTS_TABLE          = var.carts.name
          DATABASE_NAME        = "shop"
          DATABASE_PORT        = tostring(var.database.port)
          DATABASE_READER_HOST = var.database.reader_host
          DATABASE_USER        = "shop"
          DATABASE_WRITER_HOST = var.database.writer_host
          PICTURES             = var.pictures.address
        },
        var.shared_apps == null ? {} : { CHECK_ADDRESS_URL = var.shared_apps.check_address_url },
        var.office_url == null ? {} : { OFFICE_URL = var.office_url },
      )
      secrets              = { APP_SETTINGS = var.app_settings.arns[local.region] }
      secrets_kms_key_arns = [var.app_settings.key_arns[local.region]]

      inline_policies = merge(
        {
          read-carts     = var.carts.reader_policy_json
          write-carts    = var.carts.writer_policy_json
          read-pictures  = var.pictures.reader_policy_json
          write-pictures = var.pictures.writer_policy_json
        },
        { for name, policy in var.database.connect_policies_json : "database-${name}" => policy },
        var.shared_apps == null ? {} : { check-address = var.shared_apps.client_policy_json },
      )
    }
  }

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "address" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }
  count     = var.behind_accelerator ? 0 : 1

  application   = var.application
  environment   = var.environment
  name          = "app"
  type          = "public"
  domain_name   = var.domain_name
  existing_zone = { id = var.zone_id }

  records = {
    app = {
      description = "The shop, behind the load balancer"
      name        = ""
      type        = "A"
      alias       = { name = module.load_balancer.dns_name, zone_id = module.load_balancer.zone_id }
    }
  }
}

# A company outside of ours reaches the shop from its own network in AWS, and sees nothing else of ours.
module "partner_door" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"
  count  = length(var.partner_account_ids) == 0 ? 0 : 1

  application         = var.application
  environment         = var.environment
  name                = "partner"
  type                = "network"
  vpc_id              = var.vpc_id
  subnet_ids          = var.subnet_ids["app"]
  security_group_ids  = [var.security_group_ids["partner"]]
  deletion_protection = var.protect
  network_options     = { check_private_link_traffic = false }

  target_groups = {
    shop = {
      target_type  = "alb"
      port         = 443
      targets      = { shop = { id = module.load_balancer.arn } }
      health_path  = var.health_path
      health_check = { protocol = "HTTPS" }
    }
  }
  listeners = { https = { port = 443, forward_to = "shop" } }
}

module "partner_service" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint-service?ref=<version>"
  count  = length(var.partner_account_ids) == 0 ? 0 : 1

  application                = var.application
  environment                = var.environment
  name                       = "partner"
  network_load_balancer_arns = { shop = module.partner_door[0].arn }
  allowed_principals         = { for name, id in var.partner_account_ids : name => "arn:${local.partition}:iam::${id}:root" }
  accept_connections         = var.partner_endpoint_ids
  private_dns                = { name = "partner.${var.domain_name}" }
}

# Shows AWS that the private name of this way is ours. AWS finds the record by itself.
module "partner_proof" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }
  count     = length(var.partner_account_ids) == 0 ? 0 : 1

  application   = var.application
  environment   = var.environment
  name          = "partner"
  type          = "public"
  domain_name   = var.domain_name
  existing_zone = { id = var.zone_id }

  records = {
    proof = {
      description = "Shows AWS that partner.${var.domain_name} is ours"
      name        = "${module.partner_service[0].private_dns_name_configuration.name}.partner"
      type        = "TXT"
      ttl         = 1800
      values      = [module.partner_service[0].private_dns_name_configuration.value]
    }
  }
}
