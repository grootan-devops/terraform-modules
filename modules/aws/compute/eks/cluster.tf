resource "terraform_data" "fixed" {
  input = {
    name         = local.rendered_name
    ip_family    = var.ip_family
    service_cidr = var.service_cidr
    key          = var.encryption == "customer_key" ? var.kms_key_arn : "aws_key"
  }

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output.name == local.rendered_name && self.output.ip_family == var.ip_family && self.output.service_cidr == var.service_cidr
      error_message = "application, environment, name, ip_family and service_cidr cannot change, because AWS would delete the cluster and make a new, empty one. Put the old values back, or make a second cluster and move the apps."
    }

    postcondition {
      condition     = self.output.key == (var.encryption == "customer_key" ? var.kms_key_arn : "aws_key")
      error_message = "encryption and kms_key_arn of a cluster cannot change. Put the old values back. The disks of a node group can have another key with disk.kms_key_arn."
    }
  }
}

module "log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-eks"
  tags              = var.tags
  log_group_name    = "/aws/eks/${local.rendered_name}/cluster"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logs.retention_in_days
}

#trivy:ignore:AWS-0038
#trivy:ignore:AWS-0039
resource "aws_eks_cluster" "this" {
  name                          = local.rendered_name
  role_arn                      = module.cluster_role.arn
  version                       = var.kubernetes_version
  enabled_cluster_log_types     = var.logs.create ? var.logs.types : []
  bootstrap_self_managed_addons = false
  deletion_protection           = var.deletion_protection
  force_update_version          = var.control_plane.force_update ? true : null
  tags                          = local.tags

  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }

  vpc_config {
    subnet_ids                = var.subnet_ids
    security_group_ids        = var.security_group_ids
    endpoint_private_access   = true
    endpoint_public_access    = var.api.public
    public_access_cidrs       = var.api.public ? var.api.public_cidrs : null
    control_plane_egress_mode = var.control_plane.own_egress ? "CUSTOMER_ROUTED" : null
  }

  kubernetes_network_config {
    ip_family         = var.ip_family
    service_ipv4_cidr = var.service_cidr
  }

  upgrade_policy {
    support_type = var.extended_support ? "EXTENDED" : "STANDARD"
  }

  control_plane_scaling_config {
    tier = var.control_plane.tier
  }

  zonal_shift_config {
    enabled = var.zonal_shift
  }

  dynamic "encryption_config" {
    for_each = var.encryption == "customer_key" ? [var.kms_key_arn] : []

    content {
      resources = ["secrets"]

      provider {
        key_arn = encryption_config.value
      }
    }
  }

  dynamic "kube_api_server_config" {
    for_each = var.control_plane.event_ttl != null || var.control_plane.node_ports != null ? [var.control_plane] : []

    content {
      event_ttl = kube_api_server_config.value.event_ttl

      dynamic "service_node_port_range" {
        for_each = kube_api_server_config.value.node_ports[*]

        content {
          min_port = service_node_port_range.value.from
          max_port = service_node_port_range.value.to
        }
      }
    }
  }

  dynamic "kube_controller_manager_config" {
    for_each = var.control_plane.finished_pods != null || var.control_plane.pod_scaling_interval != null ? [var.control_plane] : []

    content {
      dynamic "pod_gc_controller_config" {
        for_each = kube_controller_manager_config.value.finished_pods[*]

        content {
          terminated_pod_gc_threshold = pod_gc_controller_config.value
        }
      }

      dynamic "horizontal_pod_autoscaler_controller_config" {
        for_each = kube_controller_manager_config.value.pod_scaling_interval[*]

        content {
          horizontal_pod_autoscaler_sync_period = horizontal_pod_autoscaler_controller_config.value
        }
      }
    }
  }

  dynamic "kube_scheduler_config" {
    for_each = var.control_plane.pack_nodes ? ["MostAllocated"] : []

    content {
      node_resources_fit {
        scoring_strategy {
          type = kube_scheduler_config.value
        }
      }
    }
  }

  depends_on = [module.cluster_role, module.log_group, data.aws_eks_cluster_versions.this, data.aws_kms_key.this, terraform_data.fixed]

  lifecycle {
    precondition {
      condition     = length(distinct(data.aws_subnet.this[*].availability_zone)) >= 2
      error_message = "subnet_ids are in ${join(", ", distinct(data.aws_subnet.this[*].availability_zone))}. EKS needs at least two zones."
    }

    postcondition {
      condition     = var.control_plane.own_egress || self.vpc_config[0].control_plane_egress_mode != "CUSTOMER_ROUTED"
      error_message = "control_plane.own_egress cannot go back to false, because AWS keeps this choice for the life of the cluster. Put own_egress = true back."
    }
  }
}

resource "aws_vpc_security_group_ingress_rule" "api_cidr" {
  for_each = var.api.from_cidrs

  security_group_id = local.cluster_security_group_id
  description       = "Kubernetes API for ${each.key}"
  cidr_ipv4         = strcontains(each.value, ":") ? null : each.value
  cidr_ipv6         = strcontains(each.value, ":") ? each.value : null
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = merge(local.tags, { Name = "${local.rendered_name}-api-${each.key}" })
}

resource "aws_vpc_security_group_ingress_rule" "api_group" {
  for_each = var.api.from_security_groups

  security_group_id            = local.cluster_security_group_id
  description                  = "Kubernetes API for ${each.key}"
  referenced_security_group_id = each.value
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  tags                         = merge(local.tags, { Name = "${local.rendered_name}-api-${each.key}" })
}

resource "aws_vpc_security_group_ingress_rule" "api_prefix_list" {
  for_each = var.api.from_prefix_lists

  security_group_id = local.cluster_security_group_id
  description       = "Kubernetes API for ${each.key}"
  prefix_list_id    = each.value
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = merge(local.tags, { Name = "${local.rendered_name}-api-${each.key}" })
}
