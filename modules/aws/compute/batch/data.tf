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
      error_message = "kms_key_arn must be a key in ${data.aws_region.current.region}, the Region of the jobs."
    }
  }
}

data "aws_subnet" "this" {
  for_each = local.subnets

  id = each.value
}

data "aws_eks_cluster" "this" {
  count = var.eks_cluster == null ? 0 : 1

  name = local.eks_cluster_name

  lifecycle {
    postcondition {
      condition     = try(self.access_config[0].authentication_mode, "") == "API"
      error_message = "The EKS cluster must use the authentication mode API, as compute/eks does. Batch gets no access by itself in the other modes."
    }
  }
}
