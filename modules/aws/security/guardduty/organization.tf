resource "aws_guardduty_organization_admin_account" "this" {
  count = var.delegated_admin_account_id == null ? 0 : 1

  admin_account_id = var.delegated_admin_account_id

  depends_on = [aws_guardduty_detector.this]
}

resource "aws_guardduty_organization_configuration" "this" {
  count = var.organization == null ? 0 : 1

  detector_id                      = local.detector_id
  auto_enable_organization_members = var.organization.auto_enable
}

resource "aws_guardduty_organization_configuration_feature" "this" {
  for_each = lookup(local.features, "organization", {})

  detector_id = local.detector_id
  name        = each.key
  auto_enable = each.value.on ? var.organization.auto_enable : "NONE"

  dynamic "additional_configuration" {
    for_each = each.value.extras

    content {
      name        = additional_configuration.key
      auto_enable = additional_configuration.value ? var.organization.auto_enable : "NONE"
    }
  }

  depends_on = [aws_guardduty_organization_configuration.this]
}

resource "aws_guardduty_member" "this" {
  for_each = var.members

  detector_id                = local.detector_id
  account_id                 = each.value.account_id
  email                      = each.value.email
  invite                     = each.value.invite
  invitation_message         = each.value.message
  disable_email_notification = !each.value.invite

  lifecycle {
    ignore_changes = [email]
  }
}

resource "aws_guardduty_member_detector_feature" "this" {
  for_each = local.member_features

  detector_id = local.detector_id
  account_id  = aws_guardduty_member.this[each.value.label].account_id
  name        = each.value.feature
  status      = each.value.on ? "ENABLED" : "DISABLED"

  dynamic "additional_configuration" {
    for_each = each.value.extras

    content {
      name   = additional_configuration.key
      status = additional_configuration.value ? "ENABLED" : "DISABLED"
    }
  }
}

resource "aws_guardduty_invite_accepter" "this" {
  count = var.accept_invitation_from == null ? 0 : 1

  detector_id       = local.detector_id
  master_account_id = var.accept_invitation_from
}
