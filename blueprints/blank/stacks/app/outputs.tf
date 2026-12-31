output "key_arn" {
  description = "KMS key of this layer, for a role that reads its logs."
  type        = string
  value       = module.key.arn
}
