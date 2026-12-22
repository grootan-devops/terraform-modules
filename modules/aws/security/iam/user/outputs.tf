output "id" {
  description = "User ID, which is the user name."
  type        = string
  value       = aws_iam_user.this.id
}

output "arn" {
  description = "User ARN. Pass it to trusted_principals of security/iam/role."
  type        = string
  value       = aws_iam_user.this.arn
}

output "encrypted_password" {
  description = "Console password, encrypted with login_profile.pgp_key and base64 encoded. Give it to the person who holds the private key. Null without a login profile."
  type        = string
  value       = one(aws_iam_user_login_profile.this[*].encrypted_password)
}

output "service_credentials" {
  description = "Generated user name and secret of each service_credentials entry, by key. Pass the secret to security/secrets-manager. An imported credential has no secret."
  type        = map(object({ username = string, secret = string }))
  sensitive   = true
  value = {
    for key, credential in aws_iam_service_specific_credential.this : key => {
      username = try(coalesce(credential.service_user_name, credential.service_credential_alias), null)
      secret   = try(coalesce(credential.service_password, credential.service_credential_secret), null)
    }
  }
}

output "ssh_key_ids" {
  description = "ID of each ssh_public_keys entry, by key. It is the SSH user name for CodeCommit."
  type        = map(string)
  value       = { for key, ssh in aws_iam_user_ssh_key.this : key => ssh.ssh_public_key_id }
}
