resource "aws_eks_node_group" "this" {
  cluster_name    = var.cluster_name
  node_group_name = local.rendered_name
  node_role_arn   = module.node_role.arn
  subnet_ids      = var.network.subnet_ids
  version         = var.kubernetes_version

  ami_type       = var.compute.ami_type
  capacity_type  = var.compute.capacity_type
  instance_types = var.compute.instance_types
  labels         = var.compute.labels

  launch_template {
    id      = aws_launch_template.this.id
    version = aws_launch_template.this.latest_version
  }

  scaling_config {
    min_size     = var.scaling.min_size
    max_size     = var.scaling.max_size
    desired_size = coalesce(var.scaling.desired_size, var.scaling.min_size)
  }

  update_config {
    max_unavailable            = var.update.max_unavailable
    max_unavailable_percentage = var.update.max_unavailable_percentage
  }

  node_repair_config {
    enabled = var.repair.enabled
  }

  dynamic "taint" {
    for_each = var.compute.taints

    content {
      key    = taint.value.key
      value  = taint.value.value
      effect = taint.value.effect
    }
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition     = !var.ha.multi_az || length(local.subnet_azs) >= 2
      error_message = "ha.multi_az needs subnets in at least two Availability Zones. network.subnet_ids are in ${length(local.subnet_azs)} AZ(s): ${join(", ", local.subnet_azs)}."
    }
    precondition {
      condition     = !var.ha.multi_az || var.scaling.min_size >= 2
      error_message = "ha.multi_az needs scaling.min_size of at least 2. Got ${var.scaling.min_size}."
    }
    # The autoscaler owns desired size after creation (the cluster autoscaler or Karpenter-style tools).
    ignore_changes = [scaling_config[0].desired_size]
  }

  depends_on = [module.node_role]
}
