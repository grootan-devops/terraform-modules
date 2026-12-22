data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

# V2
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
    # EBS volumes are created in the stack's Region, so the key must be there too (inference, spec OQ-10).
    postcondition {
      condition     = try(split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the volumes are created."
    }
  }
}

# with_decryption = false: a SecureString is never decrypted into state; the postcondition rejects it.
data "aws_ssm_parameter" "ami" {
  count = var.image.ssm_parameter_name != null ? 1 : 0

  name            = var.image.ssm_parameter_name
  with_decryption = false

  lifecycle {
    # V10
    postcondition {
      condition     = self.type == "String"
      error_message = "image.ssm_parameter_name ${var.image.ssm_parameter_name} is a ${self.type} parameter. Allowed: a String parameter whose value is an AMI ID (never a SecureString)."
    }
  }
}

# Looked up by ID only (no most_recent search). Deprecated AMIs are not returned unless the caller owns them.
data "aws_ami" "this" {
  filter {
    name   = "image-id"
    values = [local.resolved_ami_id]
  }

  lifecycle {
    # V9
    postcondition {
      condition     = self.state == "available"
      error_message = "AMI ${self.id} is in state ${self.state}. Allowed: available."
    }
    # V9: warm pools and stop or start need an EBS root; the launch template encrypts the root volume.
    postcondition {
      condition     = self.root_device_type == "ebs"
      error_message = "AMI ${self.id} has root device type ${self.root_device_type}. Allowed: ebs (instance-store AMIs are not supported)."
    }
    # V9 (spec OQ-12): extra EBS mappings in the AMI would launch volumes the template does not encrypt with kms_key_arn.
    postcondition {
      condition     = length([for mapping in self.block_device_mappings : mapping.device_name if mapping.device_name != self.root_device_name && length(mapping.ebs) > 0]) == 0
      error_message = "AMI ${self.id} has EBS mappings besides the root device ${self.root_device_name}: ${jsonencode([for mapping in self.block_device_mappings : mapping.device_name if mapping.device_name != self.root_device_name && length(mapping.ebs) > 0])}. Allowed: only the root EBS mapping; declare extra volumes in data_volumes instead."
    }
    # V13
    postcondition {
      condition     = !contains([for volume in values(var.data_volumes) : volume.device_name], self.root_device_name)
      error_message = "data_volumes uses the AMI root device name ${self.root_device_name}: ${jsonencode([for key, volume in var.data_volumes : key if volume.device_name == self.root_device_name])}. Allowed: data volume device names other than the root device."
    }
  }
}

data "aws_subnet" "this" {
  for_each = local.subnet_map

  id = each.value

  lifecycle {
    # V4
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "Subnet ${self.id} is in VPC ${self.vpc_id}. Allowed: subnets in network.vpc_id ${var.network.vpc_id} (the launch template security groups and the group subnets must share one VPC)."
    }
  }
}

data "aws_ec2_instance_type" "this" {
  for_each = toset(var.instance.types)

  instance_type = each.value

  lifecycle {
    # V9
    postcondition {
      condition     = contains(self.supported_architectures, data.aws_ami.this.architecture)
      error_message = "Instance type ${each.value} supports ${jsonencode(self.supported_architectures)}, but AMI ${data.aws_ami.this.id} is ${data.aws_ami.this.architecture}. Allowed: instance types whose architectures include the AMI architecture."
    }
    # V9
    postcondition {
      condition     = contains(self.supported_root_device_types, "ebs")
      error_message = "Instance type ${each.value} supports root device types ${jsonencode(self.supported_root_device_types)}. Allowed: types that support an EBS root volume."
    }
    # V11
    postcondition {
      condition     = self.ebs_encryption_support != "unsupported"
      error_message = "Instance type ${each.value} does not support EBS encryption. Allowed: instance types with EBS encryption support (every volume this module launches is encrypted)."
    }
    # V26: a Spot share needs every type to be offered as Spot.
    postcondition {
      condition     = !local.spot_share || contains(self.supported_usages_classes, "spot")
      error_message = "Instance type ${each.value} is not offered as Spot (usage classes ${jsonencode(self.supported_usages_classes)}) and purchase.on_demand_percentage_above_base is below 100. Allowed: Spot-capable types, or a pure On-Demand group."
    }
  }
}

data "aws_lb_target_group" "this" {
  for_each = var.target_group_arns

  arn = each.value

  lifecycle {
    # V21 (inference, spec OQ-18)
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "Target group ${each.key} (${each.value}) is in VPC ${self.vpc_id}. Allowed: target groups in network.vpc_id ${var.network.vpc_id}."
    }
  }
}

data "aws_iam_role" "existing" {
  count = var.instance_profile.role_name != null ? 1 : 0

  name = var.instance_profile.role_name

  lifecycle {
    # V28
    postcondition {
      condition     = strcontains(self.assume_role_policy, "ec2.${data.aws_partition.current.dns_suffix}")
      error_message = "Role ${self.name} does not trust ec2.${data.aws_partition.current.dns_suffix} in its trust policy. Allowed: an existing role that EC2 can assume (Principal Service ec2.${data.aws_partition.current.dns_suffix}, sts:AssumeRole)."
    }
  }
}
