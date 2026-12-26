resource "terraform_data" "region" {
  input = local.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "cluster_role" {
  source = "../../security/iam/role"

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-eks-${terraform_data.region.output}"
  description              = "Control plane of the cluster ${local.rendered_name}."
  trusted_services         = ["eks.amazonaws.com"]
  managed_policy_arns      = ["${local.aws_policy}/AmazonEKSClusterPolicy"]
}

module "node_role" {
  source = "../../security/iam/role"
  count  = local.own_node_role ? 0 : 1

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-eks-node-${terraform_data.region.output}"
  description              = "Nodes of the cluster ${local.rendered_name}."
  trusted_services         = ["ec2.amazonaws.com"]
  managed_policy_arns = concat(
    ["${local.aws_policy}/AmazonEKSWorkerNodePolicy", "${local.aws_policy}/AmazonEC2ContainerRegistryPullOnly"],
    var.session_manager ? ["${local.aws_policy}/AmazonSSMManagedInstanceCore"] : [],
    var.node_role == null ? [] : var.node_role.managed_policy_arns,
  )
}

module "addon_role" {
  source   = "../../security/iam/role"
  for_each = local.addon_roles

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-eks-${replace(each.key, "_", "-")}-${terraform_data.region.output}"
  description              = "Add-on ${each.key} of the cluster ${local.rendered_name}."
  trusted_services         = ["pods.eks.amazonaws.com"]
  managed_policy_arns      = each.value.managed
  inline_policies          = each.value.inline
}

module "app_role" {
  source   = "../../security/iam/role"
  for_each = local.app_roles

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-app-${each.key}-${terraform_data.region.output}"
  description              = "App ${each.key} in the cluster ${local.rendered_name}."
  trusted_services         = ["pods.eks.amazonaws.com"]
  managed_policy_arns      = each.value.managed_policy_arns
  inline_policies = merge(
    { for name, policy in each.value.inline_policies : name => { json = policy } },
    { for name in ["module"] : name => { statements = local.app_statements[each.key] } if length(local.app_statements[each.key]) > 0 },
  )
}

module "autoscaler_role" {
  source = "../../security/iam/role"
  count  = var.cluster_autoscaler == null ? 0 : 1

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-eks-autoscaler-${terraform_data.region.output}"
  description              = "Cluster Autoscaler of ${local.rendered_name}."
  trusted_services         = ["pods.eks.amazonaws.com"]

  inline_policies = {
    scale = {
      statements = {
        FindNodes = {
          actions   = ["autoscaling:DescribeAutoScalingGroups", "autoscaling:DescribeAutoScalingInstances", "autoscaling:DescribeLaunchConfigurations", "autoscaling:DescribeScalingActivities", "autoscaling:DescribeTags", "ec2:DescribeImages", "ec2:DescribeInstanceTypes", "ec2:DescribeLaunchTemplateVersions", "ec2:GetInstanceTypesFromInstanceRequirements"]
          resources = ["*"]
        }
        ReadNodeGroups = {
          actions   = ["eks:DescribeNodegroup"]
          resources = ["arn:${local.partition}:eks:${local.region}:${local.account_id}:nodegroup/${local.rendered_name}/*"]
        }
        ChangeSize = {
          actions    = ["autoscaling:SetDesiredCapacity", "autoscaling:TerminateInstanceInAutoScalingGroup"]
          resources  = ["arn:${local.partition}:autoscaling:${local.region}:${local.account_id}:autoScalingGroup:*"]
          conditions = [{ test = "StringEquals", variable = "aws:ResourceTag/k8s.io/cluster-autoscaler/${local.rendered_name}", values = ["owned"] }]
        }
      }
    }
  }
}

module "fargate_role" {
  source = "../../security/iam/role"
  count  = length(var.fargate_profiles) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-eks-fargate-${terraform_data.region.output}"
  description              = "Starts the Fargate pods of ${local.rendered_name}."
  trusted_services         = ["eks-fargate-pods.amazonaws.com"]
  managed_policy_arns      = ["${local.aws_policy}/AmazonEKSFargatePodExecutionRolePolicy"]

  trust_conditions = {
    "eks-fargate-pods.amazonaws.com" = {
      source_arns = ["arn:${local.partition}:eks:${local.region}:${local.account_id}:fargateprofile/${local.rendered_name}/*"]
    }
  }
}
