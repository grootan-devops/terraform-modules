output "id" {
  description = "Vector bucket ARN. The resource has no separate ID; the provider identifies it by ARN."
  value       = aws_s3vectors_vector_bucket.this.vector_bucket_arn
}

output "arn" {
  description = "Vector bucket ARN."
  value       = aws_s3vectors_vector_bucket.this.vector_bucket_arn
}

output "name" {
  description = "Vector bucket name, <application>-<environment>-<name>."
  value       = aws_s3vectors_vector_bucket.this.vector_bucket_name
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the bucket and every index, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "index_arns" {
  description = "Map of index name to index ARN. Empty when indexes is empty."
  value       = { for key, index in aws_s3vectors_index.this : key => index.index_arn }
}

output "reader_policy_json" {
  description = "IAM policy JSON for a reader role: s3vectors:GetIndex, GetVectors, ListVectors and QueryVectors on the indexes, ListIndexes on the bucket, and kms:Decrypt on the key. Attach it to each reader role; the module attaches nothing. Null when indexes is empty."
  value       = local.reader_policy
}

output "writer_policy_json" {
  description = "IAM policy JSON for a writer role: s3vectors:PutVectors and DeleteVectors on the indexes, and kms:Decrypt on the key. Attach it to each writer role; the module attaches nothing. Null when indexes is empty."
  value       = local.writer_policy
}
