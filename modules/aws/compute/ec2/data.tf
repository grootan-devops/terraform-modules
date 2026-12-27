data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  count = var.encryption == "customer_key" ? 1 : 0

  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled && self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn must be an enabled customer managed key."
    }

    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT" && self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn must have the spec SYMMETRIC_DEFAULT and the usage ENCRYPT_DECRYPT. Got ${self.key_spec} and ${self.key_usage}."
    }

    postcondition {
      condition     = try(split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn must be a key in ${data.aws_region.current.region}, the Region of the disks."
    }
  }
}

data "aws_ssm_parameter" "image" {
  count = var.image.id == null ? 1 : 0

  name            = local.image_parameter
  with_decryption = false

  lifecycle {
    postcondition {
      condition     = self.type == "String"
      error_message = "image.ssm_parameter_name must be a parameter of the type String with an AMI ID. Got ${self.type}."
    }
  }
}

data "aws_ami" "this" {
  owners             = local.image_owners
  include_deprecated = true

  filter {
    name   = "image-id"
    values = [local.image_id]
  }

  lifecycle {
    postcondition {
      condition     = self.state == "available" && self.root_device_type == "ebs"
      error_message = "The image ${self.id} must be available and start from an EBS disk. Got ${self.state} and ${self.root_device_type}."
    }

    postcondition {
      condition     = length([for mapping in self.block_device_mappings : mapping.device_name if mapping.device_name != self.root_device_name && length(mapping.ebs) > 0]) == 0
      error_message = "The image ${self.id} brings more disks than the one with the system, and the module could not encrypt them. Use an image with one disk, and data_disks for the others."
    }

    postcondition {
      condition     = !contains([for disk in values(var.data_disks) : disk.device_name], self.root_device_name)
      error_message = "data_disks must not use ${self.root_device_name}, the device of the disk with the system."
    }
  }
}

data "aws_ec2_instance_type" "this" {
  for_each = toset(local.instance_types)

  instance_type = each.value

  lifecycle {
    postcondition {
      condition     = contains(self.supported_architectures, data.aws_ami.this.architecture)
      error_message = "${each.value} runs ${join(" or ", self.supported_architectures)}, but the image ${data.aws_ami.this.id} is for ${data.aws_ami.this.architecture}."
    }

    postcondition {
      condition     = var.spot == null || contains(self.supported_usages_classes, "spot")
      error_message = "${each.value} is not offered as Spot."
    }

    postcondition {
      condition     = try(var.cpu_options.cores, null) == null ? true : contains(self.valid_cores, var.cpu_options.cores) && contains(self.valid_threads_per_core, var.cpu_options.threads_per_core)
      error_message = "cpu_options does not fit ${each.value}. It allows ${join(", ", self.valid_cores)} cores and ${join(" or ", self.valid_threads_per_core)} threads for each core."
    }

    postcondition {
      condition     = length(setsubtract([for feature, on in { amd-sev-snp = try(var.cpu_options.sev_snp, null), nested-virtualization = try(var.cpu_options.nested_virtualization, null) } : feature if coalesce(on, false)], self.supported_cpu_features)) == 0
      error_message = "cpu_options asks for something that ${each.value} does not have. It offers: ${join(", ", self.supported_cpu_features)}."
    }

    postcondition {
      condition     = !var.nitro_enclaves || self.nitro_enclaves_support == "supported"
      error_message = "${each.value} does not support nitro_enclaves."
    }

    postcondition {
      condition     = try(var.group.bandwidth_weighting, null) == null ? true : contains(self.bandwidth_weightings, var.group.bandwidth_weighting)
      error_message = "${each.value} does not support this group.bandwidth_weighting. It allows: ${join(", ", self.bandwidth_weightings)}."
    }
  }
}

data "aws_subnet" "this" {
  count = length(local.subnet_ids)

  id = local.subnet_ids[count.index]
}
