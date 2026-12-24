output "id" {
  description = "ID of the topic, which is its ARN."
  type        = string
  value       = aws_sns_topic.this.id
}

output "arn" {
  description = "ARN of the topic, for sns_topic_arn of other modules and producers of integration/sqs. Does not wait for the topic policy."
  type        = string
  value       = aws_sns_topic.this.arn
}

output "ready_arn" {
  description = "The same ARN, but only when the topic policy is in place. For services that send a test message at once, such as notifications of storage/s3/standard."
  type        = string
  value       = aws_sns_topic.this.arn
  depends_on  = [aws_sns_topic_policy.this]
}

output "name" {
  description = "Name of the topic, with .fifo on a FIFO topic. It is the dimension TopicName of the metrics."
  type        = string
  value       = aws_sns_topic.this.name
}

output "kms_key_arn" {
  description = "ARN of your key, as the key check read it. Null with aws_key."
  type        = string
  value       = one(data.aws_kms_key.this[*].arn)
}

output "publisher_policy_json" {
  description = "IAM policy that sends messages to this topic, with the rights on your key. For inline_policies of security/iam/role."
  type        = string
  value       = local.publisher_policy
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
