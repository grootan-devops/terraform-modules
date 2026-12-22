output "id" {
  description = "Provider ID of the multi-Region cluster."
  value       = aws_memorydb_multi_region_cluster.this.id
}

output "arn" {
  description = "ARN of the multi-Region cluster. The ARN carries no Region."
  value       = aws_memorydb_multi_region_cluster.this.arn
}

output "multi_region_cluster_name" {
  description = "Full multi-Region cluster name, AWS prefix included. Pass it to database/memorydb multi_region.cluster_name in each Region. Opaque: do not parse it."
  value       = aws_memorydb_multi_region_cluster.this.multi_region_cluster_name
}

output "status" {
  description = "Status of the multi-Region cluster as AWS reports it (for example available). Unknown until apply."
  value       = aws_memorydb_multi_region_cluster.this.status
}

output "primary_region" {
  description = "Region of the primary provider alias."
  value       = data.aws_region.primary.region
}

output "replica_region" {
  description = "Region of the replica provider alias."
  value       = data.aws_region.replica.region
}

output "kms_key_arn" {
  description = "ARN of the primary-Region KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.primary.arn
}

output "replica_kms_key_arn" {
  description = "ARN of the replica-Region KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.replica.arn
}
