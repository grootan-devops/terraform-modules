output "secret_arns" {
  description = "Label to secret: database, app, finance, payment, and with a warehouse also warehouse and stock."
  type        = map(string)
  value       = { for label, secret in module.secret : label => secret.arn }
}

output "secrets_key_arn" {
  description = "Key of the secrets. Who reads one needs kms:Decrypt on it."
  type        = string
  value       = module.key.arn
}

output "team_vpn_address" {
  description = "Name of the VPN for the team. Null without it."
  type        = string
  value       = one(module.team_vpn[*].dns_name)
}
