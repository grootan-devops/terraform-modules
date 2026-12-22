module "cluster_role" {
  source = "../../../security/iam/role"

  application = var.application
  environment = var.environment
  name        = "${var.name}-cluster"
  tags        = var.tags
  description = "EKS control plane role for cluster ${local.rendered_name}."

  trusted_services = ["eks.amazonaws.com"]

  managed_policy_arns = {
    eks_cluster = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonEKSClusterPolicy"
  }

  permissions_boundary_arn = var.permissions_boundary_arn
}
