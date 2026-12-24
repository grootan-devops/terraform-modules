resource "aws_sesv2_email_identity" "this" {
  email_identity         = var.identity
  configuration_set_name = aws_sesv2_configuration_set.this.configuration_set_name
  tags                   = local.tags

  dynamic "dkim_signing_attributes" {
    for_each = local.is_domain ? [1] : []

    content {
      next_signing_key_length = "RSA_2048_BIT"
    }
  }
}

resource "aws_sesv2_email_identity_mail_from_attributes" "this" {
  count = var.mail_from == null ? 0 : 1

  email_identity         = aws_sesv2_email_identity.this.email_identity
  mail_from_domain       = var.mail_from.domain
  behavior_on_mx_failure = var.mail_from.reject_without_mx ? "REJECT_MESSAGE" : "USE_DEFAULT_VALUE"
}

resource "aws_sesv2_email_identity_feedback_attributes" "this" {
  email_identity           = aws_sesv2_email_identity.this.email_identity
  email_forwarding_enabled = var.forward_feedback_by_email
}

resource "aws_sesv2_email_identity_policy" "this" {
  count = length(var.senders) + length(var.cognito_user_pools) == 0 ? 0 : 1

  email_identity = aws_sesv2_email_identity.this.email_identity
  policy_name    = "senders"
  policy         = local.senders_policy

  lifecycle {
    precondition {
      condition     = length(local.senders_policy) <= 4096
      error_message = "The policy for senders has ${length(local.senders_policy)} characters. AWS allows 4,096. Use account ARNs (:root) in place of single roles, and * in place of single user pools."
    }
  }
}
