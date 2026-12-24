output "id" {
  description = "ID of the distribution, to remove copies after a release."
  type        = string
  value       = local.distribution_id
}

output "arn" {
  description = "ARN of the distribution, for the policy of the bucket and its key."
  type        = string
  value       = local.distribution_arn
}

output "domain_name" {
  description = "Name that AWS gave, for the alias record in network/route53/zone. With multi_tenant use routing_endpoints."
  type        = string
  value       = local.standard ? aws_cloudfront_distribution.this[0].domain_name : aws_cloudfront_multitenant_distribution.this[0].domain_name
}

output "hosted_zone_id" {
  description = "Zone ID of CloudFront for the alias record. The same for everybody."
  type        = string
  value       = "Z2FDTNDATAQYW2"
}

output "routing_endpoints" {
  description = "For multi_tenant: label of each connection group to the name for the CNAME record of its tenants."
  type        = map(string)
  value       = { for key, item in aws_cloudfront_connection_group.this : key => item.routing_endpoint }
}

output "tenant_ids" {
  description = "Label of each tenant to its ID."
  type        = map(string)
  value       = { for key, item in aws_cloudfront_distribution_tenant.this : key => item.id }
}

output "static_ips" {
  description = "Fixed IP addresses of the site. Empty without static_ips."
  type        = list(string)
  value       = try(tolist(aws_cloudfront_anycast_ip_list.this[0].anycast_ips), [])
}

output "static_ips_id" {
  description = "ID of the list of fixed addresses, for connection_groups of another call. Null without one."
  type        = string
  value       = local.static_ips_id
}

output "function_arns" {
  description = "Label of each function to its ARN."
  type        = map(string)
  value       = { for key, item in aws_cloudfront_function.this : key => item.arn }
}

output "key_value_store_arns" {
  description = "Label of each table to its ARN, to fill it another way."
  type        = map(string)
  value       = { for key, item in aws_cloudfront_key_value_store.this : key => item.arn }
}

output "public_key_ids" {
  description = "Label of each public key to its ID, which your app needs to sign a link."
  type        = map(string)
  value       = { for key, item in aws_cloudfront_public_key.this : key => item.id }
}

output "vpc_origin_ids" {
  description = "Label of each private origin to its ID, for vpc_origin_id of another call."
  type        = map(string)
  value       = { for key, item in aws_cloudfront_vpc_origin.this : key => item.id }
}

output "log_group_name" {
  description = "Name of the log group. Null without logs in CloudWatch."
  type        = string
  value       = one(module.logs[*].name)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns

  precondition {
    condition     = data.aws_region.current.region == "us-east-1" || !var.logs.create && !var.alarms.create
    error_message = "logs and alarms of CloudFront work only with a provider in us-east-1. This one is in ${data.aws_region.current.region}. Use providers = { aws = aws.us_east_1 }."
  }
}
