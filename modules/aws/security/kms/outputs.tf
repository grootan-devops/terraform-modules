output "id" {
  description = "Key ID of the primary key."
  type        = string
  value       = aws_kms_key.this.key_id
  depends_on  = [aws_kms_key_policy.this, aws_kms_replica_key.this]
}

output "arn" {
  description = "ARN of the primary key. Pass this to the kms_key_arn input of other modules."
  type        = string
  value       = aws_kms_key.this.arn
  depends_on  = [aws_kms_key_policy.this, aws_kms_replica_key.this]
}

output "alias" {
  description = "Alias name of the key, alias/<application>-<environment>-<name> by default. For application code that names the key in SDK calls."
  type        = string
  value       = aws_kms_alias.this.name
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
