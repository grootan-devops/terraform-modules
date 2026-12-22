terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# One module instance per account. Configure each provider with the credentials (for example an
# assumed role) of that account.
provider "aws" {
  alias  = "management"
  region = "eu-west-1"
}

provider "aws" {
  alias  = "network"
  region = "eu-west-1"
}

provider "aws" {
  alias  = "partner"
  region = "eu-west-1"
}

# Management account: turns on RAM sharing with AWS Organizations, so organization and OU
# principals can be used and in-organization shares need no invitation.
module "ram_management" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = {
    aws = aws.management
  }

  application = "org"
  environment = "prod"
  name        = "ram"

  organization = {
    enable_sharing = true
  }
}

# Network (owning) account: shares subnets with an OU inside the organization, and a Resolver rule
# with one partner account outside it.
module "ram_network" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = {
    aws = aws.network
  }

  application = "network"
  environment = "prod"
  name        = "shared"

  tags = {
    Team = "platform-network"
  }

  shares = {
    subnets = {
      resource_arns = [
        "arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0",
        "arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0fedcba9876543210",
      ]
      principals      = ["arn:aws:organizations::999999999999:ou/o-a1b2c3d4e5/ou-ab12-cdef3456"]
      permission_arns = ["arn:aws:ram::aws:permission/AWSRAMDefaultPermissionSubnet"]
      tags = {
        Purpose = "workload-subnets"
      }
    }

    partner-dns = {
      allow_external_principals = true
      resource_arns             = ["arn:aws:route53resolver:eu-west-1:111111111111:resolver-rule/rslvr-rr-0123456789abcdef0"]
      principals                = ["333333333333"]
    }
  }

  depends_on = [module.ram_management]
}

# Partner (receiving) account outside the organization: accepts the invitation for the shared
# Resolver rule. Inside the organization, with sharing enabled, no invitation is needed.
module "ram_partner" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = {
    aws = aws.partner
  }

  application = "partner"
  environment = "prod"
  name        = "dns"

  invitations = {
    network-dns = {
      share_arn = module.ram_network.share_arns["partner-dns"]
    }
  }

  # The invitation exists only after the principal association in the network account.
  depends_on = [module.ram_network]
}

output "share_arns" {
  value = module.ram_network.share_arns
}

output "accepted_share_arns" {
  value = module.ram_partner.invitation_resource_share_arns
}
