#trivy:ignore:AWS-0053
resource "aws_lb" "this" {
  count = var.create_load_balancer ? 1 : 0

  name                             = local.load_balancer_name
  load_balancer_type               = var.type
  internal                         = var.type == "gateway" ? null : !var.public
  ip_address_type                  = var.ip_type
  subnets                          = length(var.fixed_addresses) == 0 ? var.subnet_ids : null
  security_groups                  = var.type == "gateway" ? null : var.security_group_ids
  enable_deletion_protection       = var.deletion_protection
  enable_cross_zone_load_balancing = var.type == "application" ? null : var.cross_zone == true
  enable_zonal_shift               = var.type == "gateway" ? null : var.zonal_shift
  tags                             = local.tags

  idle_timeout                                = var.type == "application" ? local.application.idle_timeout_seconds : null
  client_keep_alive                           = var.type == "application" ? local.application.keep_alive_seconds : null
  enable_http2                                = var.type == "application" ? local.application.http2 : null
  drop_invalid_header_fields                  = var.type == "application" ? local.application.drop_invalid_headers : null
  desync_mitigation_mode                      = var.type == "application" ? local.application.desync_mode : null
  preserve_host_header                        = var.type == "application" ? local.application.preserve_host_header : null
  xff_header_processing_mode                  = var.type == "application" ? local.application.forwarded_for : null
  enable_xff_client_port                      = var.type == "application" ? local.application.forwarded_for_port : null
  enable_tls_version_and_cipher_suite_headers = var.type == "application" ? local.application.tls_headers : null
  enable_waf_fail_open                        = var.type == "application" ? local.application.allow_when_waf_fails : null

  dns_record_client_routing_policy                             = var.type == "network" ? local.network.zone_affinity : null
  enforce_security_group_inbound_rules_on_private_link_traffic = var.type == "network" && length(var.security_group_ids) > 0 ? (local.network.check_private_link_traffic ? "on" : "off") : null
  secondary_ips_auto_assigned_per_subnet                       = var.type == "network" ? local.network.extra_ips_per_subnet : null
  enable_prefix_for_ipv6_source_nat                            = var.type == "network" && var.ip_type == "dualstack" ? (local.network.ipv6_source_nat ? "on" : "off") : null

  dynamic "subnet_mapping" {
    for_each = var.fixed_addresses

    content {
      subnet_id            = var.subnet_ids[subnet_mapping.key]
      allocation_id        = subnet_mapping.value.allocation_id
      private_ipv4_address = subnet_mapping.value.private_ip
      ipv6_address         = subnet_mapping.value.ipv6_address
    }
  }

  dynamic "ipam_pools" {
    for_each = var.type == "application" ? local.application.ipam_pool_id[*] : []

    content {
      ipv4_ipam_pool_id = ipam_pools.value
    }
  }

  dynamic "minimum_load_balancer_capacity" {
    for_each = var.reserved_capacity_units[*]

    content {
      capacity_units = minimum_load_balancer_capacity.value
    }
  }

  dynamic "access_logs" {
    for_each = var.logs.access[*]

    content {
      bucket  = access_logs.value.bucket
      prefix  = access_logs.value.prefix
      enabled = true
    }
  }

  dynamic "connection_logs" {
    for_each = var.logs.connection[*]

    content {
      bucket  = connection_logs.value.bucket
      prefix  = connection_logs.value.prefix
      enabled = true
    }
  }

  dynamic "health_check_logs" {
    for_each = var.logs.health_check[*]

    content {
      bucket  = health_check_logs.value.bucket
      prefix  = health_check_logs.value.prefix
      enabled = true
    }
  }
}

resource "aws_globalaccelerator_cross_account_attachment" "this" {
  count = length(var.global_accelerator_account_ids) > 0 ? 1 : 0

  name       = "${local.rendered_name}-${split(":", aws_lb.this[0].arn)[3]}"
  principals = var.global_accelerator_account_ids
  tags       = local.tags

  resource {
    endpoint_id = aws_lb.this[0].arn
    region      = split(":", aws_lb.this[0].arn)[3]
  }
}
