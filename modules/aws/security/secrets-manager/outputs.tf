output "id" {
  description = "ID of the secret, which is its ARN."
  type        = string
  value       = aws_secretsmanager_secret.this.id
}

output "arn" {
  description = "ARN of the secret, with the six characters that AWS adds. Pass it to the module that uses the secret. It exists before the secret has a value."
  type        = string
  value       = aws_secretsmanager_secret.this.arn
}

output "replica_arns" {
  description = "Region to ARN of the copy there, for apps in that Region. Empty without replicas."
  type        = map(string)
  value       = local.replica_arns
}

output "reader_policy_json" {
  description = "IAM policy that reads the value here and in the replicas, with kms:Decrypt on your keys. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["reader"]
}

output "writer_policy_json" {
  description = "IAM policy that stores a new value, but cannot read it, with the rights on your key. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["writer"]
}
