data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "kms_key_arn ${var.kms_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = contains(["SYMMETRIC_DEFAULT"], self.key_spec)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in the caller's account."
    }
    # CloudWatch Logs needs the key in the log group's Region; the logs service principal is regional.
    postcondition {
      condition     = try(split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the flow log group is created."
    }
  }
}

# Opted-in Availability Zones only; Local Zones and Wavelength Zones are out of scope.
data "aws_availability_zones" "this" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }

  lifecycle {
    # V6
    postcondition {
      condition     = length(self.names) >= local.az_count
      error_message = "ha asks for ${local.az_count} AZs but the Region offers ${length(self.names)} available AZs (${join(", ", self.names)}). Lower ha.az_count."
    }
    postcondition {
      condition     = var.ha.availability_zone_names == null ? true : length(setsubtract(var.ha.availability_zone_names, self.names)) == 0
      error_message = "ha.availability_zone_names ${jsonencode(var.ha.availability_zone_names)} must be available AZs of this Region: ${join(", ", self.names)}."
    }
  }
}

# service plus service_type selects one service; a service that is not offered with that type in the
# Region fails the read at plan.
data "aws_vpc_endpoint_service" "this" {
  for_each = local.endpoint_services

  service      = each.value.service
  service_type = each.value.type

  lifecycle {
    # V28
    postcondition {
      condition     = each.value.policy == null && length(each.value.bucket_arns) == 0 ? true : self.vpc_endpoint_policy_supported
      error_message = "Endpoint ${each.key}: service ${self.service_name} does not support endpoint policies. Remove the policy."
    }
    postcondition {
      condition     = each.value.type != "Interface" ? true : length(setsubtract(local.azs, self.availability_zones)) == 0
      error_message = "Endpoint ${each.key}: service ${self.service_name} is not available in every AZ of the VPC. Missing: ${join(", ", setsubtract(local.azs, self.availability_zones))}. Pin ha.availability_zone_names to AZs the service supports."
    }
    postcondition {
      condition     = each.value.type != "Interface" || !var.endpoints.interface.private_dns_enabled ? true : length(compact(concat([self.private_dns_name], try(tolist(self.private_dns_names), [])))) > 0
      error_message = "Endpoint ${each.key}: service ${self.service_name} has no private DNS name. Set endpoints.interface.private_dns_enabled = false."
    }
  }
}
