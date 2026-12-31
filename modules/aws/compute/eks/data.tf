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
      error_message = "kms_key_arn must be a key in ${data.aws_region.current.region}, the Region of the cluster."
    }
  }
}

data "aws_subnet" "this" {
  count = length(var.subnet_ids)

  id = var.subnet_ids[count.index]
}

data "aws_eks_cluster_versions" "this" {
  cluster_versions_only = [var.kubernetes_version]
  include_all           = true

  lifecycle {
    postcondition {
      condition     = contains(concat(["STANDARD_SUPPORT"], var.extended_support ? ["EXTENDED_SUPPORT"] : []), try(self.cluster_versions[0].version_status, "UNKNOWN"))
      error_message = "Kubernetes ${var.kubernetes_version} has the status ${try(self.cluster_versions[0].version_status, "UNKNOWN")} in EKS. Raise kubernetes_version to one in standard support, or set extended_support = true for one in extended support, at a higher price."
    }
  }
}

data "aws_eks_addon_version" "this" {
  for_each = { for key, addon in local.addons : key => addon if !startswith(addon.version, "v") }

  addon_name         = each.value.name
  kubernetes_version = var.kubernetes_version
  most_recent        = each.value.version == "latest"
}

data "aws_ssm_parameter" "node_release" {
  for_each = { for name, group in var.node_groups : name => group if group.newest_image }

  name            = "/aws/service/eks/optimized-ami/${var.kubernetes_version}/amazon-linux-2023/${local.node_groups[each.key].arm ? "arm64" : "x86_64"}/standard/recommended/release_version"
  with_decryption = false
}
