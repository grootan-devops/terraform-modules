output "archive" {
  description = "Bucket and key for the trail of all accounts."
  type        = object({ bucket_name = string, trail_key_arn = string })
  value       = { bucket_name = module.trail_files.ready.name, trail_key_arn = module.key.arn }
}

output "sink_arns" {
  description = "Where the accounts of a Region send what this account may look at: home and second."
  type        = object({ home = string, second = string })
  value       = { home = module.look.sink_arn, second = module.look_second.sink_arn }
}

output "vault_arns" {
  description = "Vaults for copies of backups: home and second."
  type        = object({ home = string, second = string })
  value       = { home = module.vault.arn, second = module.vault_second.arn }
}
