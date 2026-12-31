resource "terraform_data" "fixed" {
  input = {
    name        = local.domain_name
    kms_key_arn = coalesce(var.kms_key_arn, "aws_key")
    network     = var.public_access == null ? "a VPC" : "the internet"
  }

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output.name == local.domain_name
      error_message = "This call has the domain ${self.output.name}, and the inputs now ask for ${local.domain_name}. A new name would delete the domain with its data. Set domain_name = \"${self.output.name}\", or make another module call and move the data."
    }

    postcondition {
      condition     = self.output.kms_key_arn == coalesce(var.kms_key_arn, "aws_key")
      error_message = "${self.output.name} uses ${self.output.kms_key_arn}. AWS cannot change the key of a domain. Take the old encryption and kms_key_arn back, or make another module call and move the data."
    }

    postcondition {
      condition     = self.output.network == (var.public_access == null ? "a VPC" : "the internet")
      error_message = "${self.output.name} is in ${self.output.network}, and AWS cannot move it. Take the old subnets or public_access back, or make another module call and move the data."
    }
  }
}

#trivy:ignore:AWS-0042
resource "aws_opensearch_domain" "this" {
  domain_name      = local.domain_name
  engine_version   = "OpenSearch_${var.engine_version}"
  ip_address_type  = var.ip_type
  access_policies  = local.access_policy
  advanced_options = length(var.advanced_options) > 0 ? var.advanced_options : null
  tags             = local.tags

  cluster_config {
    instance_type                 = var.data_nodes.type
    instance_count                = local.data_count
    dedicated_master_enabled      = var.master_nodes != null
    dedicated_master_type         = try(var.master_nodes.type, null)
    dedicated_master_count        = try(var.master_nodes.count, null)
    zone_awareness_enabled        = local.zone_count > 1
    multi_az_with_standby_enabled = var.standby
    warm_enabled                  = var.warm_nodes != null
    warm_type                     = try(var.warm_nodes.type, null)
    warm_count                    = try(var.warm_nodes.count, null)

    dynamic "zone_awareness_config" {
      for_each = local.zone_count > 1 ? [local.zone_count] : []

      content {
        availability_zone_count = zone_awareness_config.value
      }
    }

    dynamic "cold_storage_options" {
      for_each = var.warm_nodes == null ? [] : [var.warm_nodes.cold]

      content {
        enabled = cold_storage_options.value
      }
    }

    dynamic "node_options" {
      for_each = var.coordinator_nodes == null ? [] : [var.coordinator_nodes]

      content {
        node_type = "coordinator"

        node_config {
          enabled = node_options.value.enabled
          type    = node_options.value.enabled ? node_options.value.type : null
          count   = node_options.value.enabled ? node_options.value.count : null
        }
      }
    }
  }

  ebs_options {
    ebs_enabled = !local.own_disks
    volume_type = local.own_disks ? null : "gp3"
    volume_size = local.own_disks ? null : local.disk_gib
    iops        = local.own_disks ? null : coalesce(var.data_nodes.iops, 3000)
    throughput  = local.own_disks ? null : coalesce(var.data_nodes.mib_per_second, 125)
  }

  encrypt_at_rest {
    enabled    = true
    kms_key_id = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
  }

  node_to_node_encryption {
    enabled = true
  }

  domain_endpoint_options {
    enforce_https                   = true
    tls_security_policy             = var.tls_policy
    custom_endpoint_enabled         = var.custom_domain != null
    custom_endpoint                 = try(var.custom_domain.name, null)
    custom_endpoint_certificate_arn = try(var.custom_domain.certificate_arn, null)
  }

  advanced_security_options {
    enabled                        = true
    internal_user_database_enabled = false

    master_user_options {
      master_user_arn = var.admin_role_arn
    }

    dynamic "jwt_options" {
      for_each = var.jwt == null ? [] : [var.jwt]

      content {
        enabled     = true
        jwks_url    = jwt_options.value.jwks_url
        public_key  = jwt_options.value.public_key
        subject_key = jwt_options.value.user_claim
        roles_key   = jwt_options.value.roles_claim
      }
    }
  }

  dynamic "vpc_options" {
    for_each = var.public_access == null ? [var.subnets] : []

    content {
      subnet_ids         = [for index, id in values(vpc_options.value) : id if index < local.zone_count]
      security_group_ids = var.security_group_ids
    }
  }

  dynamic "cognito_options" {
    for_each = var.cognito == null ? [] : [var.cognito]

    content {
      enabled          = true
      user_pool_id     = cognito_options.value.user_pool_id
      identity_pool_id = cognito_options.value.identity_pool_id
      role_arn         = cognito_options.value.role == null ? module.cognito_role[0].arn : cognito_options.value.role.arn
    }
  }

  dynamic "identity_center_options" {
    for_each = var.identity_center == null ? [] : [var.identity_center]

    content {
      enabled_api_access           = true
      identity_center_instance_arn = identity_center_options.value.instance_arn
      subject_key                  = identity_center_options.value.user_name_from
      roles_key                    = identity_center_options.value.group_name_from
    }
  }

  dynamic "aiml_options" {
    for_each = var.ai == null ? [] : [var.ai]

    content {
      natural_language_query_generation_options {
        desired_state = aiml_options.value.natural_language ? "ENABLED" : "DISABLED"
      }

      s3_vectors_engine {
        enabled = aiml_options.value.s3_vectors
      }

      serverless_vector_acceleration {
        enabled = aiml_options.value.gpu_vectors
      }
    }
  }

  dynamic "log_publishing_options" {
    for_each = local.logs

    content {
      log_type                 = log_publishing_options.value
      cloudwatch_log_group_arn = module.logs[log_publishing_options.key].arn
      enabled                  = true
    }
  }

  auto_tune_options {
    desired_state       = var.maintenance.auto_tune && !local.is_t3 ? "ENABLED" : "DISABLED"
    use_off_peak_window = var.maintenance.auto_tune && !local.is_t3
    rollback_on_disable = "NO_ROLLBACK"
  }

  off_peak_window_options {
    enabled = true

    off_peak_window {
      window_start_time {
        hours   = var.maintenance.start_hour
        minutes = var.maintenance.start_minute
      }
    }
  }

  software_update_options {
    auto_software_update_enabled = var.maintenance.software_updates
  }

  deployment_strategy_options {
    deployment_strategy = var.maintenance.save_capacity ? "CapacityOptimized" : "Default"
  }

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = length(local.access_policy) <= 102400
      error_message = "The policy of the domain has ${length(local.access_policy)} characters. AWS allows 102400. Take fewer clients."
    }
  }

  depends_on = [terraform_data.fixed, module.logs, module.cognito_role]
}
