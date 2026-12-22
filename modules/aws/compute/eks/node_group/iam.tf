module "node_role" {
  source = "../../../security/iam/role"

  application = var.application
  environment = var.environment
  name        = "${var.name}-node"
  tags        = var.tags
  description = "EKS managed node role for node group ${local.rendered_name}."

  trusted_services = ["ec2.amazonaws.com"]

  managed_policy_arns = values(merge(
    {
      eks_worker_node = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonEKSWorkerNodePolicy"
      ecr_read_only   = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
    },
    var.node_role.cni_policy ? {
      eks_cni = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonEKS_CNI_Policy"
    } : {}
  ))

  permissions_boundary_arn = var.permissions_boundary_arn
}
