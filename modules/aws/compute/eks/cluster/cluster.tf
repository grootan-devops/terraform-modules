resource "aws_eks_cluster" "this" {
  name     = local.rendered_name
  role_arn = module.cluster_role.arn
  version  = var.kubernetes.version

  enabled_cluster_log_types     = var.logging.types
  bootstrap_self_managed_addons = true
  deletion_protection           = var.protection.deletion_protection

  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = var.access.bootstrap_cluster_creator_admin
  }

  encryption_config {
    resources = ["secrets"]

    provider {
      key_arn = data.aws_kms_key.this.arn
    }
  }

  kubernetes_network_config {
    ip_family         = var.kubernetes.ip_family
    service_ipv4_cidr = var.kubernetes.service_ipv4_cidr
  }

  vpc_config {
    subnet_ids                = var.network.subnet_ids
    security_group_ids        = concat(aws_security_group.this[*].id, var.network.security_group_ids)
    endpoint_private_access   = var.endpoint.private_access
    endpoint_public_access    = var.endpoint.public_access
    public_access_cidrs       = var.endpoint.public_access ? var.endpoint.public_access_cidrs : null
    control_plane_egress_mode = "AWS_MANAGED"
  }

  upgrade_policy {
    support_type = "STANDARD"
  }

  control_plane_scaling_config {
    tier = "standard"
  }

  zonal_shift_config {
    enabled = var.ha.zonal_shift
  }

  dynamic "kube_api_server_config" {
    for_each = var.control_plane.event_ttl != null || var.control_plane.service_node_port_range != null ? [var.control_plane] : []

    content {
      event_ttl = kube_api_server_config.value.event_ttl

      dynamic "service_node_port_range" {
        for_each = kube_api_server_config.value.service_node_port_range == null ? [] : [kube_api_server_config.value.service_node_port_range]

        content {
          min_port = service_node_port_range.value.min_port
          max_port = service_node_port_range.value.max_port
        }
      }
    }
  }

  dynamic "kube_controller_manager_config" {
    for_each = var.control_plane.terminated_pod_gc_threshold == null ? [] : [var.control_plane.terminated_pod_gc_threshold]

    content {
      pod_gc_controller_config {
        terminated_pod_gc_threshold = kube_controller_manager_config.value
      }
    }
  }

  dynamic "kube_scheduler_config" {
    for_each = var.control_plane.scheduler_scoring_strategy == null ? [] : [var.control_plane.scheduler_scoring_strategy]

    content {
      node_resources_fit {
        scoring_strategy {
          type = kube_scheduler_config.value.type

          dynamic "resource" {
            for_each = kube_scheduler_config.value.resource_weights

            content {
              name   = resource.key
              weight = resource.value
            }
          }
        }
      }
    }
  }

  tags = local.tags

  # The role's policy attachment and the log group must exist before the cluster, and the cluster
  # must be deleted before them (provider docs; EKS creates an unencrypted log group if it is absent).
  # The version check (standard support only) runs before the cluster is planned.
  depends_on = [module.cluster_role, module.log_group, data.aws_eks_cluster_versions.this]

  lifecycle {
    # The provider silently ignores a changed encryption key on an existing cluster (G1).
    replace_triggered_by = [terraform_data.kms_key]

    precondition {
      condition     = length(local.subnet_az_ids) >= 2
      error_message = "network.subnet_ids ${jsonencode(var.network.subnet_ids)} are in ${length(local.subnet_az_ids)} Availability Zone(s) (${join(", ", local.subnet_az_ids)}); EKS needs subnets in at least 2."
    }

    precondition {
      condition     = length(local.service_cidr_overlaps) == 0
      error_message = "kubernetes.service_ipv4_cidr ${coalesce(var.kubernetes.service_ipv4_cidr, "null")} overlaps VPC CIDR(s) ${join(", ", local.service_cidr_overlaps)}; it must not overlap any CIDR block of VPC ${var.network.vpc_id}."
    }
  }
}

resource "terraform_data" "kms_key" {
  triggers_replace = var.kms_key_arn
}
