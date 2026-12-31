output "id" {
  description = "Role ID, which is the role name."
  type        = string
  value       = aws_iam_role.this.id
}

output "arn" {
  description = "Role ARN. Pass it to the AWS service that uses the role."
  type        = string
  value       = aws_iam_role.this.arn
}

output "name" {
  description = "Role name as created. Above 64 characters it is shortened and ends in a hash."
  type        = string
  value       = aws_iam_role.this.name
}

output "unique_id" {
  description = "Unique ID of the role (AROA...). It changes when the role is replaced."
  type        = string
  value       = aws_iam_role.this.unique_id
}

output "policy_arns" {
  description = "ARN of each policy in managed_policies, by key. Pass one to managed_policy_arns of another role to share it."
  type        = map(string)
  value       = { for key, policy in aws_iam_policy.this : key => policy.arn }
}

output "instance_profile_name" {
  description = "Instance profile name for iam_instance_profile of an EC2 instance. Null when create_instance_profile is false."
  type        = string
  value       = one(aws_iam_instance_profile.this[*].name)
}
