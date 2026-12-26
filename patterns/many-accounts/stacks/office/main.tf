data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id  = data.aws_caller_identity.current.account_id
  partition   = data.aws_partition.current.partition
  region      = data.aws_region.current.region
  cidr_blocks = { for tier, first in { public = 0, office = 1 } : tier => { for index, zone in var.network.zones : zone => cidrsubnet(var.network.cidr_block, 8, first * 16 + index) } }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "office"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vpc/${var.application}-${var.environment}-*"]
      }]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "office"
  cidr_block  = var.network.cidr_block
  ipam        = { pool_id = var.pool_id }
  kms_key_arn = module.key.arn

  subnets = {
    public = { type = "public", cidr_blocks = local.cidr_blocks["public"] }
    office = { type = "private", cidr_blocks = local.cidr_blocks["office"] }
  }
  nat       = { mode = "single_zone", zone = var.network.zones[0] }
  flow_logs = { cloudwatch = { retention_in_days = var.log_retention_in_days } }
}

# Same account, same Region: two networks and no hub between them. Only these two meet.
module "to_shop" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-peering?ref=<version>"
  providers = { aws.accepter = aws }

  application = var.application
  environment = var.environment
  name        = "office-to-shop"

  requester = {
    vpc_id      = module.vpc.id
    cidr_blocks = module.vpc.cidr_blocks
    routes      = { route_table_ids = { office = module.vpc.route_table_ids["office"] } }
  }
  accepter = {
    vpc_id      = var.shop_vpc.id
    cidr_blocks = var.shop_vpc.cidr_blocks
    routes      = { route_table_ids = { for tier in ["app", "database"] : tier => var.shop_vpc.route_table_ids[tier] } }
  }
  dns_resolution = true
}

#trivy:ignore:AWS-0104
module "office_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "office"
  vpc_id      = module.vpc.id

  # The group of the shop is in the other network. A peering in the same Region lets one group name the other.
  ingress = { shop = { security_group_id = var.shop_app_group_id, from_port = var.office_port, to_port = var.office_port } }
  egress = {
    https    = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Patches and AWS" }
    database = { security_group_id = var.shop_database_group_id, from_port = 5432, to_port = 5432 }
  }

  depends_on = [module.to_shop]
}

module "office" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application        = var.application
  environment        = var.environment
  name               = "office"
  instance_type      = var.office_server_type
  security_group_ids = [module.office_group.id]
  kms_key_arn        = module.key.arn
  single             = { subnet_id = module.vpc.subnet_ids["office"][0], termination_protection = var.protect }
  user_data          = templatefile("${path.module}/start.sh", { port = var.office_port, program = file("${path.module}/office.py") })
  alarms             = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}
