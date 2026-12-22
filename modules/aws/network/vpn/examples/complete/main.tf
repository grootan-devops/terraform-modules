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

# Pre-shared keys created manually and agreed with the on-premises team. Supply them at run time
# (for example TF_VAR_tunnel1_preshared_key from the pipeline's secret store); never commit them in a
# tfvars file. They are still written to Terraform state, so the state backend must be encrypted and
# access-restricted.
variable "tunnel1_preshared_key" {
  description = "IKE pre-shared key for tunnel 1."
  type        = string
  sensitive   = true
  nullable    = false
}

variable "tunnel2_preshared_key" {
  description = "IKE pre-shared key for tunnel 2."
  type        = string
  sensitive   = true
  nullable    = false
}

# VPN to a transit gateway with static routes to the office network. The VPN attachment is propagated
# into the hub's shared route table. Tunnel options are explicit; the inside CIDRs and the pre-shared keys
# are chosen by the caller.
module "vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpn?ref=<version>"

  application = "network"
  environment = "prod"
  name        = "office"

  customer_gateway = {
    ip_address  = "198.51.100.10"
    bgp_asn     = 65000
    device_name = "office-edge-1"
  }

  target = {
    transit_gateway_id = "tgw-0123456789abcdef0"
  }

  routing = {
    static_routes                                = ["192.168.10.0/24", "192.168.20.0/24"]
    transit_gateway_route_table_id               = "tgw-rtb-0123456789abcdef0"
    propagate_to_transit_gateway_route_table_ids = ["tgw-rtb-0123456789abcdef1"]
  }

  tunnels = {
    tunnel1 = {
      inside_cidr                  = "169.254.10.0/30"
      phase1_dh_group_numbers      = [20]
      phase2_dh_group_numbers      = [20]
      phase1_encryption_algorithms = ["AES256"]
    }
    tunnel2 = {
      inside_cidr                  = "169.254.11.0/30"
      phase1_dh_group_numbers      = [20]
      phase2_dh_group_numbers      = [20]
      phase1_encryption_algorithms = ["AES256"]
    }
  }

  tunnel_preshared_keys = {
    tunnel1 = var.tunnel1_preshared_key
    tunnel2 = var.tunnel2_preshared_key
  }

  tags = {
    CostCentre = "network"
  }
}

output "vpn_connection_id" {
  description = "VPN connection ID."
  value       = module.vpn.id
}

output "tunnel_outside_ips" {
  description = "Public IPs of the two AWS VPN endpoints."
  value       = module.vpn.tunnel_outside_ips
}
