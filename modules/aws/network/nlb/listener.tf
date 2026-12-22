resource "aws_lb_listener" "this" {
  for_each = var.listeners

  load_balancer_arn        = aws_lb.this.arn
  port                     = each.value.port
  protocol                 = each.value.protocol
  ssl_policy               = each.value.protocol == "TLS" ? coalesce(each.value.ssl_policy, local.default_ssl_policy) : null
  certificate_arn          = each.value.certificate_arn
  alpn_policy              = each.value.alpn_policy
  tcp_idle_timeout_seconds = each.value.tcp_idle_timeout_seconds

  dynamic "mutual_authentication" {
    for_each = each.value.mutual_authentication == null ? [] : [each.value.mutual_authentication]

    content {
      mode                             = "verify"
      trust_store_arn                  = mutual_authentication.value.trust_store_arn
      advertise_trust_store_ca_names   = mutual_authentication.value.advertise_trust_store_ca_names == null ? null : (mutual_authentication.value.advertise_trust_store_ca_names ? "on" : "off")
      ignore_client_certificate_expiry = mutual_authentication.value.ignore_client_certificate_expiry
    }
  }

  default_action {
    type = "forward"

    forward {
      dynamic "target_group" {
        for_each = each.value.default_action.target_groups

        content {
          arn    = aws_lb_target_group.this[target_group.key].arn
          weight = target_group.value.weight
        }
      }

      dynamic "stickiness" {
        for_each = each.value.default_action.stickiness == null ? [] : [each.value.default_action.stickiness]

        content {
          enabled  = true
          duration = stickiness.value.duration
        }
      }
    }
  }

  tags = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })
}
