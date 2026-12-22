resource "aws_lb" "this" {
  name               = local.lb_name
  load_balancer_type = "application"
  internal           = !var.network.internet_facing
  ip_address_type    = var.network.ip_address_type
  subnets            = var.network.subnet_ids
  security_groups    = local.security_group_ids

  enable_deletion_protection                  = var.load_balancer.deletion_protection
  idle_timeout                                = var.load_balancer.idle_timeout
  client_keep_alive                           = var.load_balancer.client_keep_alive
  drop_invalid_header_fields                  = var.load_balancer.drop_invalid_header_fields
  desync_mitigation_mode                      = var.load_balancer.desync_mitigation_mode
  enable_http2                                = var.load_balancer.http2_enabled
  xff_header_processing_mode                  = var.load_balancer.xff_header_processing_mode
  enable_xff_client_port                      = var.load_balancer.xff_client_port_enabled
  preserve_host_header                        = var.load_balancer.preserve_host_header
  enable_tls_version_and_cipher_suite_headers = var.load_balancer.tls_version_and_cipher_suite_headers_enabled
  enable_waf_fail_open                        = var.load_balancer.waf_fail_open
  enable_zonal_shift                          = var.load_balancer.zonal_shift_enabled

  # A disabled log type keeps its block while a bucket is set, so turning logs off is an update, not a silent drop.
  dynamic "access_logs" {
    for_each = var.access_logs.bucket == null ? [] : [var.access_logs]

    content {
      enabled = access_logs.value.enabled
      bucket  = access_logs.value.bucket
      prefix  = access_logs.value.prefix
    }
  }

  dynamic "connection_logs" {
    for_each = var.connection_logs.bucket == null ? [] : [var.connection_logs]

    content {
      enabled = connection_logs.value.enabled
      bucket  = connection_logs.value.bucket
      prefix  = connection_logs.value.prefix
    }
  }

  dynamic "health_check_logs" {
    for_each = var.health_check_logs.bucket == null ? [] : [var.health_check_logs]

    content {
      enabled = health_check_logs.value.enabled
      bucket  = health_check_logs.value.bucket
      prefix  = health_check_logs.value.prefix
    }
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition     = length(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone])) == length(var.network.subnet_ids)
      error_message = "network.subnet_ids are in Availability Zones ${jsonencode([for subnet in data.aws_subnet.this : subnet.availability_zone])}. Allowed: one subnet per Availability Zone, in at least two Availability Zones."
    }

    precondition {
      condition     = !startswith(lower(local.lb_name), "internal-")
      error_message = "The load balancer name \"${local.lb_name}\" starts with internal-. Allowed: a name that does not start with internal- (AWS reserves it); change application or name."
    }
  }
}
