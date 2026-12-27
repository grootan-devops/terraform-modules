resource "aws_cognito_risk_configuration" "this" {
  count = var.threat_protection == null ? 0 : 1

  user_pool_id = aws_cognito_user_pool.this.id

  compromised_credentials_risk_configuration {
    event_filter = ["PASSWORD_CHANGE", "SIGN_IN", "SIGN_UP"]

    actions {
      event_action = var.threat_protection.block_stolen_passwords ? "BLOCK" : "NO_ACTION"
    }
  }

  account_takeover_risk_configuration {
    actions {
      low_action {
        event_action = local.risk_actions[var.threat_protection.low_risk]
        notify       = var.threat_protection.notify_users
      }

      medium_action {
        event_action = local.risk_actions[var.threat_protection.medium_risk]
        notify       = var.threat_protection.notify_users
      }

      high_action {
        event_action = local.risk_actions[var.threat_protection.high_risk]
        notify       = var.threat_protection.notify_users
      }
    }

    dynamic "notify_configuration" {
      for_each = var.threat_protection.notify_users ? [var.email] : []

      content {
        source_arn = notify_configuration.value.ses_identity_arn
        from       = notify_configuration.value.from
        reply_to   = notify_configuration.value.reply_to
      }
    }
  }

  dynamic "risk_exception_configuration" {
    for_each = length(var.threat_protection.blocked_ip_ranges) + length(var.threat_protection.trusted_ip_ranges) == 0 ? [] : [1]

    content {
      blocked_ip_range_list = length(var.threat_protection.blocked_ip_ranges) == 0 ? null : var.threat_protection.blocked_ip_ranges
      skipped_ip_range_list = length(var.threat_protection.trusted_ip_ranges) == 0 ? null : var.threat_protection.trusted_ip_ranges
    }
  }
}
