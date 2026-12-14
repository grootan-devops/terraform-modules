output "id" {
  description = "Key ID of the primary key."
  value       = aws_kms_key.this.key_id
}

output "arn" {
  description = "ARN of the primary key. Consumers reference this, not the alias."
  value       = aws_kms_key.this.arn
}

output "name" {
  description = "Alias name, alias/<application>-<environment>-<name>."
  value       = aws_kms_alias.this.name
}

output "alias_arn" {
  description = "ARN of the primary key's alias."
  value       = aws_kms_alias.this.arn
}

output "replica_arn" {
  description = "ARN of the replica key. Null unless replica.create = true."
  value       = one(aws_kms_replica_key.this[*].arn)
}

output "replica_id" {
  description = "Key ID of the replica key. Null unless replica.create = true."
  value       = one(aws_kms_replica_key.this[*].key_id)
}

output "replica_alias_arn" {
  description = "ARN of the replica key's alias. Null unless replica.create = true."
  value       = one(aws_kms_alias.replica[*].arn)
}
