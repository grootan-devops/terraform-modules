output "arn" {
  description = "ARN of the vector bucket."
  type        = string
  value       = aws_s3vectors_vector_bucket.this.vector_bucket_arn
  depends_on  = [aws_s3vectors_vector_bucket_policy.this]
}

output "name" {
  description = "Name of the vector bucket, for the vectorBucketName of API calls. It is known only after the bucket exists."
  type        = string
  value       = aws_s3vectors_vector_bucket.this.vector_bucket_name
  depends_on  = [aws_s3vectors_vector_bucket_policy.this]
}

output "index_arns" {
  description = "ARN of each index, by the key of indexes. A Bedrock knowledge base takes one of them."
  type        = map(string)
  value       = { for key, index in aws_s3vectors_index.this : key => index.index_arn }
}

output "reader_policy_json" {
  description = "IAM policy for a role that searches and reads vectors in the indexes, with kms:Decrypt on your keys. Without indexes it covers every index of the bucket. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json.reader
}

output "writer_policy_json" {
  description = "IAM policy for a role that writes and deletes vectors in the indexes, with kms:Decrypt on your keys. It does not read: attach reader_policy_json too if the role also searches."
  type        = string
  value       = local.access_policy_json.writer
}
