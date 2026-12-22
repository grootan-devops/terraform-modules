data "aws_caller_identity" "current" {}

# Read for the attachments rule: an ip target must be inside one of the VPC's IPv4 CIDR blocks or a
# private range. If vpc_id is unknown at plan (VPC created in the same stack), the read and the rule
# wait until apply.
data "aws_vpc" "this" {
  id = var.network.vpc_id
}

# count, not for_each: subnet IDs from a VPC module in the same stack are unknown at plan, and
# for_each over unknown values fails. The list length is known, so count plans.
data "aws_subnet" "this" {
  count = length(var.network.subnet_ids)

  id = var.network.subnet_ids[count.index]

  lifecycle {
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "Subnet ${self.id} is in VPC ${self.vpc_id}, not in network.vpc_id ${var.network.vpc_id}. Allowed: subnets of network.vpc_id only."
    }

    postcondition {
      condition     = self.owner_id == data.aws_caller_identity.current.account_id
      error_message = "Subnet ${self.id} is owned by account ${self.owner_id}, not by the caller account ${data.aws_caller_identity.current.account_id}. Allowed: subnets the caller account owns (shared subnets are not supported)."
    }

    postcondition {
      condition     = var.network.ip_address_type != "dualstack" || (self.ipv6_cidr_block_association_id != null && self.ipv6_cidr_block_association_id != "")
      error_message = "Subnet ${self.id} has no IPv6 CIDR block while network.ip_address_type is dualstack. Allowed: dualstack only when every subnet has an IPv6 CIDR block."
    }
  }
}
