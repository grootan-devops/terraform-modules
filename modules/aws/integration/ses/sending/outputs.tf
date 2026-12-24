output "id" {
  description = "The identity: the domain or email address."
  type        = string
  value       = aws_sesv2_email_identity.this.id
}

output "arn" {
  description = "ARN of the identity, for email.ses_identity_arn of security/cognito and for senders in another account. It exists before the identity is verified, but nobody can send before that."
  type        = string
  value       = aws_sesv2_email_identity.this.arn
}

output "configuration_set_name" {
  description = "Name of the configuration set, for email.configuration_set of security/cognito and for apps that name it. Mail from this account with this identity uses it by itself."
  type        = string
  value       = aws_sesv2_configuration_set.this.configuration_set_name
}

output "configuration_set_arn" {
  description = "ARN of the configuration set, for send.configuration_set_arns in the rules of integration/ses/receiving."
  type        = string
  value       = aws_sesv2_configuration_set.this.arn
}

output "dns_records" {
  description = "Every DNS record that you must create, by a fixed key: dkim_1 to dkim_3, mail_from_mx, mail_from_spf, dmarc and tracking. Each one is { name, type, ttl, records }, the arguments of aws_route53_record in the zone of network/route53/zone. Empty for an email address without mail_from and tracking."
  type        = map(object({ name = string, type = string, ttl = number, records = list(string) }))
  value       = local.dns_records
}

output "sender_policy_json" {
  description = "IAM policy that sends mail with this identity, configuration set and these templates only, also in the second Region of global_endpoint. For inline_policies of security/iam/role."
  type        = string
  value       = local.sender_policy_json
}

output "template_names" {
  description = "Label of each template to its name in AWS, for the environment variables of your app."
  type        = map(string)
  value       = { for label in keys(aws_cloudcontrolapi_resource.template) : label => local.template_names[label] }
}

output "global_endpoint_id" {
  description = "ID that your app gives as EndpointId when it sends. null without global_endpoint."
  type        = string
  value       = one(aws_sesv2_multi_region_endpoint.this[*].endpoint_id)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty while alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
