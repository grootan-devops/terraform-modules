resource "aws_launch_template" "this" {
  for_each = local.server_environments

  name                   = "${local.rendered_name}-${each.key}"
  description            = "Servers of ${local.rendered_name}-${each.key}"
  update_default_version = true
  user_data              = each.value.user_data == null ? null : base64encode(each.value.user_data)
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = each.value.root_disk.device_name

    ebs {
      encrypted             = "true"
      kms_key_id            = local.key_arn
      volume_size           = coalesce(each.value.root_disk.size, each.value.runs_on == "eks" ? 20 : 30)
      volume_type           = "gp3"
      iops                  = each.value.root_disk.iops
      throughput            = each.value.root_disk.throughput
      delete_on_termination = "true"
    }
  }

  dynamic "monitoring" {
    for_each = each.value.detailed_monitoring ? [true] : []

    content {
      enabled = true
    }
  }

  dynamic "tag_specifications" {
    for_each = toset(["instance", "volume"])

    content {
      resource_type = tag_specifications.value
      tags          = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
    }
  }
}

resource "terraform_data" "kind" {
  for_each = local.environment_kinds

  input = each.value
}

resource "aws_batch_compute_environment" "this" {
  for_each = var.compute_environments

  name_prefix = "${local.rendered_name}-${each.key}-"
  type        = "MANAGED"
  state       = each.value.enabled ? "ENABLED" : "DISABLED"
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  compute_resources {
    type                = local.resource_types[each.key]
    max_vcpus           = each.value.max_vcpus
    min_vcpus           = each.value.runs_on == "fargate" ? null : each.value.min_vcpus
    subnets             = each.value.subnet_ids
    security_group_ids  = each.value.security_group_ids
    allocation_strategy = each.value.runs_on == "fargate" ? null : each.value.spot ? "SPOT_PRICE_CAPACITY_OPTIMIZED" : "BEST_FIT_PROGRESSIVE"
    bid_percentage      = each.value.max_price_percent
    instance_type       = each.value.runs_on == "fargate" ? null : each.value.instance_types
    instance_role       = each.value.runs_on == "fargate" ? null : aws_iam_instance_profile.this[each.value.runs_on].arn
    placement_group     = each.value.placement_group

    dynamic "ec2_configuration" {
      for_each = each.value.runs_on == "fargate" ? [] : [local.image_types[each.key]]

      content {
        image_type               = ec2_configuration.value
        image_id_override        = each.value.image_id
        image_kubernetes_version = each.value.runs_on == "eks" ? data.aws_eks_cluster.this[0].version : null
      }
    }

    dynamic "launch_template" {
      for_each = each.value.runs_on == "fargate" ? [] : [aws_launch_template.this[each.key]]

      content {
        launch_template_id = launch_template.value.id
        version            = tostring(launch_template.value.latest_version)
      }
    }
  }

  dynamic "eks_configuration" {
    for_each = each.value.runs_on == "eks" ? [var.eks_cluster] : []

    content {
      eks_cluster_arn      = eks_configuration.value.arn
      kubernetes_namespace = eks_configuration.value.namespace
    }
  }

  dynamic "update_policy" {
    for_each = each.value.runs_on == "fargate" ? [] : [each.value.update]

    content {
      terminate_jobs_on_update      = update_policy.value.stop_jobs
      job_execution_timeout_minutes = update_policy.value.wait_minutes
    }
  }

  depends_on = [module.server_role]

  lifecycle {
    create_before_destroy = true
    replace_triggered_by  = [terraform_data.kind[each.key]]

    precondition {
      condition     = each.value.one_zone || length(distinct([for key in local.environment_subnets[each.key] : data.aws_subnet.this[key].availability_zone])) >= 2
      error_message = "compute_environments[\"${each.key}\"] has subnets in one zone only. Add a subnet in another zone, or set one_zone = true."
    }

    precondition {
      condition     = each.value.runs_on == "fargate" || each.value.public_ips || alltrue([for key in local.environment_subnets[each.key] : !data.aws_subnet.this[key].map_public_ip_on_launch])
      error_message = "compute_environments[\"${each.key}\"] has a subnet that gives servers a public address. Use private subnets, or set public_ips = true."
    }
  }
}

resource "aws_eks_access_policy_association" "this" {
  count = local.manages_eks_access ? 1 : 0

  cluster_name  = local.eks_cluster_name
  principal_arn = "arn:${local.partition}:iam::${local.account_id}:role/aws-service-role/batch.amazonaws.com/AWSServiceRoleForBatch"
  policy_arn    = "arn:${local.partition}:eks::aws:cluster-access-policy/AWSBatchNamespacePolicy"

  access_scope {
    type       = "namespace"
    namespaces = [var.eks_cluster.namespace]
  }

  depends_on = [aws_batch_compute_environment.this]
}
