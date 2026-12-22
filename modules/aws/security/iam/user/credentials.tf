resource "aws_iam_user_login_profile" "this" {
  count = var.login_profile != null ? 1 : 0

  user                    = aws_iam_user.this.name
  pgp_key                 = var.login_profile.pgp_key
  password_length         = var.login_profile.password_length
  password_reset_required = var.login_profile.password_reset_required
}

resource "aws_iam_service_specific_credential" "this" {
  for_each = var.service_credentials

  user_name           = aws_iam_user.this.name
  service_name        = each.value.service_name
  credential_age_days = each.value.expires_in_days
  status              = each.value.active ? "Active" : "Inactive"
}

resource "aws_iam_user_ssh_key" "this" {
  for_each = var.ssh_public_keys

  username   = aws_iam_user.this.name
  encoding   = startswith(each.value.public_key, "ssh-rsa") ? "SSH" : "PEM"
  public_key = each.value.public_key
  status     = each.value.active ? "Active" : "Inactive"
}

resource "aws_iam_signing_certificate" "this" {
  for_each = var.signing_certificates

  user_name        = aws_iam_user.this.name
  certificate_body = each.value.certificate_body
  status           = each.value.active ? "Active" : "Inactive"
}
