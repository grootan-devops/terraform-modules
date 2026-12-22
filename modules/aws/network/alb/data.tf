data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

# Keyed by position so subnet IDs that are unknown until apply (a VPC created in the same stack) still plan.
data "aws_subnet" "this" {
  for_each = { for index, id in var.network.subnet_ids : tostring(index) => id }

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "network.subnet_ids: subnet ${self.id} is in VPC ${self.vpc_id}. Allowed: subnets in network.vpc_id ${var.network.vpc_id}."
    }

    postcondition {
      condition     = tonumber(split("/", self.cidr_block)[1]) <= 27
      error_message = "network.subnet_ids: subnet ${self.id} has CIDR ${self.cidr_block}. Allowed: /27 or larger (a prefix length of 27 or less) for an Application Load Balancer."
    }

    postcondition {
      condition     = self.available_ip_address_count >= 8
      error_message = "network.subnet_ids: subnet ${self.id} has ${self.available_ip_address_count} free IP addresses. Allowed: at least 8 free addresses, which the load balancer needs to scale."
    }

    postcondition {
      condition     = var.network.ip_address_type == "ipv4" ? true : try(length(self.ipv6_cidr_block) > 0, false)
      error_message = "network.subnet_ids: subnet ${self.id} has no IPv6 CIDR, but network.ip_address_type is ${var.network.ip_address_type}. Allowed: dualstack types only with subnets that have an IPv6 CIDR."
    }
  }
}

data "aws_security_group" "existing" {
  for_each = { for index, id in var.security_group.existing_ids : tostring(index) => id }

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.name != "default"
      error_message = "security_group.existing_ids: ${self.id} is the VPC default security group. Allowed: a dedicated security group; the default group is never attached."
    }

    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "security_group.existing_ids: ${self.id} is in VPC ${self.vpc_id}. Allowed: security groups in network.vpc_id ${var.network.vpc_id}."
    }
  }
}
