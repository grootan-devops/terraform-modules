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
    # EKS envelope encryption and the CloudWatch Logs principal need the key in the cluster's Region.
    postcondition {
      condition     = split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the cluster is created."
    }
  }
}

data "aws_vpc" "this" {
  id = var.network.vpc_id

  lifecycle {
    postcondition {
      condition     = self.enable_dns_support && self.enable_dns_hostnames
      error_message = "VPC ${var.network.vpc_id} must have DNS support and DNS hostnames on, or nodes cannot register with the cluster. Got enable_dns_support = ${self.enable_dns_support}, enable_dns_hostnames = ${self.enable_dns_hostnames}."
    }
  }
}

data "aws_subnet" "this" {
  for_each = toset(var.network.subnet_ids)

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "Subnet ${each.value} is in VPC ${self.vpc_id}; every subnet must be in network.vpc_id ${var.network.vpc_id}."
    }
    postcondition {
      condition     = self.available_ip_address_count >= 6
      error_message = "Subnet ${each.value} has ${self.available_ip_address_count} free IP addresses; EKS needs at least 6 (16 recommended) for its control-plane network interfaces."
    }
    postcondition {
      condition     = self.outpost_arn == null ? true : self.outpost_arn == ""
      error_message = "Subnet ${each.value} is on an Outpost (${coalesce(self.outpost_arn, "null")}); cluster subnets cannot be on AWS Outposts."
    }
    postcondition {
      condition     = !contains(local.unsupported_az_ids, self.availability_zone_id)
      error_message = "Subnet ${each.value} is in AZ ID ${self.availability_zone_id}, where EKS cannot place control-plane network interfaces. Not allowed: ${join(", ", local.unsupported_az_ids)}."
    }
  }
}

data "aws_eks_cluster_versions" "this" {
  cluster_versions_only = [var.kubernetes.version]
  include_all           = true

  lifecycle {
    postcondition {
      condition     = length(self.cluster_versions) == 1 && try(self.cluster_versions[0].version_status == "STANDARD_SUPPORT", false)
      error_message = "kubernetes.version ${var.kubernetes.version} must be an EKS version in standard support (the upgrade policy is fixed to STANDARD; extended support is not used). EKS reports: ${jsonencode([for version in self.cluster_versions : "${version.cluster_version} ${version.version_status}"])}."
    }
  }
}

data "aws_eks_access_policies" "this" {}
