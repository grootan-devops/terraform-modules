resource "aws_opensearch_domain" "this" {
  domain_name      = local.domain_name
  engine_version   = var.engine.version
  ip_address_type  = var.endpoint.ip_address_type
  advanced_options = var.engine.advanced_options
  access_policies  = local.access_policy_json

  cluster_config {
    instance_type                 = var.cluster.instance_type
    instance_count                = var.cluster.instance_count
    dedicated_master_enabled      = var.cluster.dedicated_master.enabled
    dedicated_master_type         = var.cluster.dedicated_master.enabled ? var.cluster.dedicated_master.type : null
    dedicated_master_count        = var.cluster.dedicated_master.enabled ? var.cluster.dedicated_master.count : null
    multi_az_with_standby_enabled = var.ha.standby
    zone_awareness_enabled        = var.ha.availability_zone_count > 1
    warm_enabled                  = var.cluster.warm != null
    warm_count                    = try(var.cluster.warm.count, null)
    warm_type                     = try(var.cluster.warm.type, null)

    dynamic "zone_awareness_config" {
      for_each = var.ha.availability_zone_count > 1 ? [var.ha.availability_zone_count] : []

      content {
        availability_zone_count = zone_awareness_config.value
      }
    }

    cold_storage_options {
      enabled = try(var.cluster.warm.cold_storage_enabled, false)
    }

    dynamic "node_options" {
      for_each = var.cluster.coordinator == null ? [] : [var.cluster.coordinator]

      content {
        node_type = "coordinator"

        node_config {
          enabled = true
          count   = node_options.value.count
          type    = node_options.value.type
        }
      }
    }
  }

  ebs_options {
    ebs_enabled = var.storage.ebs_enabled
    volume_type = var.storage.ebs_enabled ? var.storage.volume_type : null
    volume_size = var.storage.ebs_enabled ? var.storage.volume_size : null
    iops        = var.storage.ebs_enabled ? var.storage.iops : null
    throughput  = var.storage.ebs_enabled && var.storage.volume_type == "gp3" ? coalesce(var.storage.throughput, 125) : null
  }

  encrypt_at_rest {
    enabled    = true
    kms_key_id = data.aws_kms_key.this.arn
  }

  node_to_node_encryption {
    enabled = true
  }

  domain_endpoint_options {
    enforce_https                   = true
    tls_security_policy             = var.endpoint.tls_security_policy
    custom_endpoint_enabled         = var.endpoint.custom != null
    custom_endpoint                 = try(var.endpoint.custom.domain_name, null)
    custom_endpoint_certificate_arn = try(var.endpoint.custom.certificate_arn, null)
  }

  advanced_security_options {
    enabled                        = var.fine_grained_access.enabled
    internal_user_database_enabled = false

    dynamic "master_user_options" {
      for_each = var.fine_grained_access.enabled ? [var.fine_grained_access.master_user_arn] : []

      content {
        master_user_arn = master_user_options.value
      }
    }

    dynamic "jwt_options" {
      for_each = var.fine_grained_access.jwt == null ? [] : [var.fine_grained_access.jwt]

      content {
        enabled     = true
        jwks_url    = jwt_options.value.jwks_url
        public_key  = jwt_options.value.public_key
        roles_key   = jwt_options.value.roles_key
        subject_key = jwt_options.value.subject_key
      }
    }
  }

  dynamic "vpc_options" {
    for_each = var.network == null ? [] : [var.network]

    content {
      subnet_ids         = vpc_options.value.subnet_ids
      security_group_ids = aws_security_group.this[*].id
    }
  }

  dynamic "cognito_options" {
    for_each = var.cognito == null ? [] : [var.cognito]

    content {
      enabled          = true
      user_pool_id     = cognito_options.value.user_pool_id
      identity_pool_id = cognito_options.value.identity_pool_id
      role_arn         = module.cognito_role[0].arn
    }
  }

  dynamic "log_publishing_options" {
    for_each = module.log_group

    content {
      log_type                 = log_publishing_options.key
      cloudwatch_log_group_arn = log_publishing_options.value.arn
      enabled                  = true
    }
  }

  auto_tune_options {
    desired_state       = var.maintenance.auto_tune.enabled ? "ENABLED" : "DISABLED"
    rollback_on_disable = var.maintenance.auto_tune.rollback_on_disable
    use_off_peak_window = true
  }

  off_peak_window_options {
    enabled = true

    dynamic "off_peak_window" {
      for_each = var.maintenance.off_peak_start == null ? [] : [split(":", var.maintenance.off_peak_start)]

      content {
        window_start_time {
          hours   = tonumber(off_peak_window.value[0])
          minutes = tonumber(off_peak_window.value[1])
        }
      }
    }
  }

  software_update_options {
    auto_software_update_enabled = var.maintenance.auto_software_update
  }

  dynamic "deployment_strategy_options" {
    for_each = var.maintenance.deployment_strategy == null ? [] : [var.maintenance.deployment_strategy]

    content {
      deployment_strategy = deployment_strategy_options.value
    }
  }

  tags = local.tags

  # The log group resource policies must exist before OpenSearch validates log publishing.
  depends_on = [module.log_group]

  lifecycle {
    # X18: AWS requires the custom endpoint certificate in the domain's account (status ISSUED cannot be read here).
    precondition {
      condition     = var.endpoint.custom == null ? true : split(":", var.endpoint.custom.certificate_arn)[4] == local.account_id
      error_message = "endpoint.custom.certificate_arn must be in the caller's account ${local.account_id}. Got ${try(var.endpoint.custom.certificate_arn, "null")}."
    }

    # X23: domain access policies are limited to 100 KiB.
    precondition {
      condition     = length(local.access_policy_json) <= 102400
      error_message = "The rendered access policy is ${length(local.access_policy_json)} characters; OpenSearch allows at most 100 KiB. Reduce access.principal_arns or access.source_cidrs."
    }

    precondition {
      condition     = length(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone])) == length(data.aws_subnet.this)
      error_message = "network.subnet_ids must be in different Availability Zones (one per zone). Got zones ${jsonencode({ for id, subnet in data.aws_subnet.this : id => subnet.availability_zone })}."
    }
  }
}
