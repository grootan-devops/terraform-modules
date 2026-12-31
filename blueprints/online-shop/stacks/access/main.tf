data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  warehouse  = var.connect_warehouse ? var.warehouse : null

  # Terraform makes the secrets empty. A person stores the values.
  secrets = merge(
    {
      database = "Password of the main user of the database, as {\"username\": \"dbadmin\", \"password\": \"...\"}."
      app      = "Keys and logins that the shop reads, as JSON."
      finance  = "Password of the main user of the data warehouse, as {\"password\": \"...\"}, with a capital letter, a small one and a digit."
      payment  = "Signing key of the payment company, as {\"signing_key\": \"...\"}. Proves that a message comes from them."
    },
    var.warehouse == null ? {} : {
      warehouse = "Two keys of the VPN, one for each tunnel, as {\"tunnel1\": \"...\", \"tunnel2\": \"...\"}. The device in the warehouse gets the same ones."
      stock     = "Login for the stock program of the warehouse, as {\"user\": \"...\", \"password\": \"...\"}."
    },
  )
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "access"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/vpn/${var.application}-${var.environment}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/client-vpn/${var.application}-${var.environment}-*",
        ]
      }]
    }
  }
}

module "secret" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"
  for_each = local.secrets

  application             = var.application
  environment             = var.environment
  name                    = each.key
  description             = each.value
  kms_key_arn             = module.key.arn
  recovery_window_in_days = var.protect ? 30 : 7
  alerts                  = { changes = { sns_topic_arn = var.alarm_topic_arn } }
}

module "warehouse_vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpn?ref=<version>"
  count  = local.warehouse == null ? 0 : 1

  application = var.application
  environment = var.environment
  name        = "warehouse"
  target      = { type = "virtual_private_gateway", vpc_id = var.vpc_id }

  connections = {
    warehouse = {
      ip_address           = local.warehouse.vpn_address
      routing              = "static"
      static_routes        = [local.warehouse.cidr_block]
      preshared_key_secret = { arn = module.secret["warehouse"].arn }
    }
  }

  routes      = { route_table_ids = var.route_table_ids, destination_cidr_blocks = [local.warehouse.cidr_block] }
  tunnel_logs = { create = true, retention_in_days = var.log_retention_in_days }
  kms_key_arn = module.key.arn
  alarms      = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts      = { tunnels = { sns_topic_arn = var.alarm_topic_arn } }
}

module "team_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"
  count  = var.team_vpn ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "team"
  domain_name = "vpn.${var.domain_name}"
  zone_id     = var.hosted_zone.id
}

module "company_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"
  count  = var.team_vpn ? 1 : 0

  application    = var.application
  environment    = var.environment
  name           = "company-${local.region}"
  saml_providers = { vpn = { metadata_document = var.company_login } }
}

module "team_vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"
  count  = var.team_vpn ? 1 : 0

  application            = var.application
  environment            = var.environment
  name                   = "team"
  server_certificate_arn = module.team_certificate[0].arn
  client_cidr            = var.team_cidr_block
  authentication         = { saml = { provider_arn = module.company_login[0].saml_provider_arns["vpn"] } }

  vpc = {
    id                 = var.vpc_id
    subnet_ids         = { for zone in slice(sort(keys(var.app_subnet_ids_by_zone)), 0, var.endpoint_zones) : zone => var.app_subnet_ids_by_zone[zone] }
    security_group_ids = [var.security_group_ids["team"]]
  }

  authorization_rules = {
    for name in var.team_groups : name => { cidr = var.cidr_block, group_id = name, description = "${name} reach the network of the shop" }
  }

  dns_servers     = [cidrhost(var.cidr_block, 2)]
  login_banner    = "Company systems. Your connection is logged."
  connection_logs = { create = true, retention_in_days = var.log_retention_in_days }
  kms_key_arn     = module.key.arn
  alarms          = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}
