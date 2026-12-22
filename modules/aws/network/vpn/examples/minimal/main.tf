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

# Site-to-site VPN from an office device to a VPC, with BGP, default tunnel options and AWS-generated
# pre-shared keys.
module "vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpn?ref=<version>"

  application = "network"
  environment = "prod"
  name        = "office"

  customer_gateway = {
    ip_address = "198.51.100.10"
    bgp_asn    = 65000
  }

  target = {
    vpc_id = "vpc-0123456789abcdef0"
  }
}

output "tunnel_outside_ips" {
  description = "Public IPs of the two AWS VPN endpoints."
  value       = module.vpn.tunnel_outside_ips
}
