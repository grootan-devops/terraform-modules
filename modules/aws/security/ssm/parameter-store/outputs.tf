output "ids" {
  description = "Key of each parameter and secret to its full name, which is its ID. Pass one to a service that reads a parameter by name."
  type        = map(string)
  value = merge(
    { for key, parameter in aws_ssm_parameter.this : key => parameter.name },
    { for key, parameter in aws_cloudcontrolapi_resource.this : key => parameter.id },
    { for key, parameter in aws_ssm_parameter.secret : key => parameter.name },
  )
}

output "arns" {
  description = "Key of each parameter and secret to its ARN. Pass one to management/appconfig (parameter = { arn = ... }), to security/ram to share an Advanced parameter, or to an ECS task definition."
  type        = map(string)
  value       = local.arns
}

output "reader_policy_json" {
  description = "IAM policy that reads everything below the path of this module, with kms:Decrypt on your key when there are secrets. For inline_policies of security/iam/role."
  type        = string
  value       = jsonencode(local.reader_policy)
}

output "secret_writer_policy_json" {
  description = "IAM policy that stores the values of the secrets, but cannot read them. For the person or CI/CD role that stores them. Null without secrets."
  type        = string
  value       = length(var.secrets) == 0 ? null : jsonencode(local.secret_writer_policy)
}
