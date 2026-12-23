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
  region = "eu-central-1"
}

locals {
  zones  = ["eu-central-1a", "eu-central-1b"]
  spokes = { orders = 1, billing = 2 }
}

module "hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"

  application  = "platform"
  environment  = "prod"
  name         = "hub"
  route_tables = ["spokes", "inspection"]

  attachments = merge(
    {
      for spoke in keys(local.spokes) : spoke => {
        id           = module.spoke_attachment[spoke].id
        route_table  = "spokes"
        propagate_to = ["inspection"]
      }
    },
    {
      egress   = { id = module.egress_attachment.id, route_table = "spokes" }
      firewall = { id = module.firewall_attachment.id, route_table = "inspection" }
    },
  )

  routes = {
    all-to-firewall = { route_table = "spokes", cidr_block = "0.0.0.0/0", attachment = "firewall" }
    to-internet     = { route_table = "inspection", cidr_block = "0.0.0.0/0", attachment = "egress" }
  }
}

module "firewall_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "firewall"
  cidr_block  = "10.250.0.0/24"
  encryption  = "aws_key"

  subnets = {
    hub = {
      type                 = "isolated"
      cidr_blocks          = { eu-central-1a = "10.250.0.0/28", eu-central-1b = "10.250.0.16/28" }
      route_table_per_zone = true
    }
    firewall = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.250.0.32/28", eu-central-1b = "10.250.0.48/28" }
    }
  }
}

module "firewall_attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "firewall"
  transit_gateway_id = module.hub.id
  vpc_id             = module.firewall_vpc.id
  subnet_ids         = module.firewall_vpc.subnet_ids_by_zone["hub"]
  appliance_mode     = true

  routes = {
    route_table_ids         = { for key, id in module.firewall_vpc.route_table_ids : key => id if startswith(key, "firewall") }
    destination_cidr_blocks = ["0.0.0.0/0"]
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "firewall"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-central-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-central-1:111122223333:log-group:/aws/network-firewall/platform-prod-central/*"] },
      ]
    }
  }
}

module "network_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/network-firewall?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "central"
  kms_key_arn = module.kms.arn

  firewall = {
    vpc_id          = module.firewall_vpc.id
    subnet_mappings = { for zone in local.zones : zone => { subnet_id = module.firewall_vpc.subnet_ids_by_zone["firewall"][zone] } }
  }

  policy = {
    home_net_cidrs = ["10.0.0.0/8"]
  }

  rule_groups = {
    between-vpcs = {
      type     = "STATEFUL"
      capacity = 10
      priority = 10
      stateful_rules = [
        { action = "PASS", protocol = "TCP", source = "$HOME_NET", destination = "$HOME_NET", destination_port = "443", sid = 1000 },
      ]
    }
    allowed-domains = {
      type     = "STATEFUL"
      capacity = 100
      priority = 20
      domain_list = {
        generated_rules_type = "ALLOWLIST"
        target_types         = ["TLS_SNI", "HTTP_HOST"]
        targets              = [".amazonaws.com", "api.example.com"]
      }
    }
  }
}

resource "aws_route" "hub_to_firewall" {
  for_each = toset(local.zones)

  route_table_id         = module.firewall_vpc.route_table_ids["hub-${each.key}"]
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = module.network_firewall.endpoint_ids[each.key]
}

module "egress_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "egress"
  cidr_block  = "10.251.0.0/24"
  encryption  = "aws_key"
  nat         = { mode = "single_zone", zone = "eu-central-1a" }

  subnets = {
    hub = {
      type        = "private"
      cidr_blocks = { eu-central-1a = "10.251.0.0/28", eu-central-1b = "10.251.0.16/28" }
    }
    public = {
      type        = "public"
      cidr_blocks = { eu-central-1a = "10.251.0.32/28", eu-central-1b = "10.251.0.48/28" }
    }
  }
}

module "egress_attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "egress"
  transit_gateway_id = module.hub.id
  vpc_id             = module.egress_vpc.id
  subnet_ids         = module.egress_vpc.subnet_ids_by_zone["hub"]

  routes = {
    route_table_ids         = { for key, id in module.egress_vpc.route_table_ids : key => id if startswith(key, "public") }
    destination_cidr_blocks = ["10.0.0.0/8"]
  }
}

module "spoke_vpc" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  for_each = local.spokes

  application = each.key
  environment = "prod"
  name        = "main"
  cidr_block  = "10.${each.value}.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.${each.value}.0.0/20", eu-central-1b = "10.${each.value}.16.0/20" }
    }
    hub = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.${each.value}.255.0/28", eu-central-1b = "10.${each.value}.255.16/28" }
    }
  }
}

module "spoke_attachment" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"
  for_each = local.spokes

  application        = each.key
  environment        = "prod"
  name               = "main"
  transit_gateway_id = module.hub.id
  vpc_id             = module.spoke_vpc[each.key].id
  subnet_ids         = module.spoke_vpc[each.key].subnet_ids_by_zone["hub"]

  routes = {
    route_table_ids         = { for key, id in module.spoke_vpc[each.key].route_table_ids : key => id if startswith(key, "app") }
    destination_cidr_blocks = ["0.0.0.0/0"]
  }
}

output "hub_id" {
  description = "ID of the transit gateway."
  value       = module.hub.id
}
