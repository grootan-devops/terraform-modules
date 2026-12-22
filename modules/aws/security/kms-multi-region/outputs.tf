output "replica_key_arn" {
  description = "ARN of the replica key, in the aws.replica Region."
  value       = aws_kms_replica_key.this.arn
  sensitive   = false
}

output "replica_key_id" {
  description = "ID of the replica key (mrk-...)."
  value       = aws_kms_replica_key.this.key_id
  sensitive   = false
}

output "replica_alias_arn" {
  description = "ARN of the replica alias."
  value       = aws_kms_alias.replica.arn
  sensitive   = false
}
