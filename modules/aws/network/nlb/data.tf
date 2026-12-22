data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {
  lifecycle {
    postcondition {
      condition = alltrue(flatten([
        for l in values(var.listeners) : [
          for arn in concat(l.certificate_arn == null ? [] : [l.certificate_arn], values(l.additional_certificate_arns)) :
          try(split(":", arn)[3] == self.region, true)
        ]
      ]))
      error_message = "Listener certificates must be in the load balancer's Region (${self.region}). Certificates in another Region: ${join(", ", flatten([for k, l in var.listeners : [for arn in concat(l.certificate_arn == null ? [] : [l.certificate_arn], values(l.additional_certificate_arns)) : "${k}: ${arn}" if try(split(":", arn)[3] != self.region, false)]]))}."
    }
  }
}

data "aws_subnet" "this" {
  for_each = local.subnet_ids_by_key

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "Subnet ${self.id} is in VPC ${self.vpc_id}, not in network.vpc_id ${var.network.vpc_id}."
    }

    # AWS needs 8 free addresses per subnet, except on an internal load balancer whose
    # private IPv4 address the caller sets in subnet_mappings.
    postcondition {
      condition = self.available_ip_address_count >= 8 || (
        !var.network.internet_facing && try(local.subnet_mappings[each.key].private_ipv4_address, null) != null
      )
      error_message = "Subnet ${self.id} has ${self.available_ip_address_count} free IP addresses. A Network Load Balancer needs at least 8 per subnet."
    }
  }
}

data "aws_availability_zone" "this" {
  for_each = local.subnet_ids_by_key

  name                   = data.aws_subnet.this[each.key].availability_zone
  all_availability_zones = true

  lifecycle {
    postcondition {
      condition     = self.zone_type == "availability-zone"
      error_message = "Subnet ${data.aws_subnet.this[each.key].id} is in ${self.name}, a ${self.zone_type}. Network Load Balancers need subnets in Availability Zones, not Local Zones or Wavelength Zones."
    }
  }
}

data "aws_security_group" "additional" {
  for_each = local.additional_security_groups

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.name != "default"
      error_message = "security_group.additional_ids must not include the VPC default security group (${self.id})."
    }

    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "Security group ${self.id} is in VPC ${self.vpc_id}, not in network.vpc_id ${var.network.vpc_id}."
    }
  }
}
