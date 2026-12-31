output "service_network_id" {
  description = "ID of the service network. Null without service_network."
  type        = string
  value       = one(aws_vpclattice_service_network.this[*].id)
  depends_on  = [aws_vpclattice_auth_policy.service_network]
}

output "service_network_arn" {
  description = "ARN of the service network. Pass it to security/ram, to the ServiceNetwork type of network/vpc-endpoint, and to other_service_networks of another call. Null without service_network."
  type        = string
  value       = one(aws_vpclattice_service_network.this[*].arn)
  depends_on  = [aws_vpclattice_auth_policy.service_network]
}

output "service_ids" {
  description = "Label of services to its ID. Pass one to service_network.other_services of another call in the same account."
  type        = map(string)
  value       = { for key, service in aws_vpclattice_service.this : key => service.id }
  depends_on  = [aws_vpclattice_auth_policy.service]
}

output "service_arns" {
  description = "Label of services to its ARN. Pass them to security/ram, and one to service_network.other_services in another account."
  type        = map(string)
  value       = { for key, service in aws_vpclattice_service.this : key => service.arn }
  depends_on  = [aws_vpclattice_auth_policy.service]
}

output "service_dns_names" {
  description = "Label of services and of service_network.other_services to the DNS name that AWS made. Clients call it, unless the service has a custom_domain."
  type        = map(string)
  value = merge(
    { for key, service in aws_vpclattice_service.this : key => one(service.dns_entry[*].domain_name) },
    { for key, association in aws_vpclattice_service_network_service_association.other_service : key => one(association.dns_entry[*].domain_name) },
  )
}

output "service_dns_zone_ids" {
  description = "Label of services to the hosted zone ID of its DNS name, for an alias record that you make yourself."
  type        = map(string)
  value       = { for key, service in aws_vpclattice_service.this : key => one(service.dns_entry[*].hosted_zone_id) }
}

output "target_group_arns" {
  description = "<service>/<target group> to ARN, for compute that registers its own targets, such as ECS services and Auto Scaling groups. Changes when the group is replaced."
  type        = map(string)
  value       = { for key, group in aws_vpclattice_target_group.this : key => group.arn }
}

output "client_policies_json" {
  description = "Label of services to an IAM policy that lets a role call it. Pass one to inline_policies of security/iam/role for each client."
  type        = map(string)
  value = {
    for key, service in aws_vpclattice_service.this : key => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = "InvokeLatticeService"
        Effect   = "Allow"
        Action   = "vpc-lattice-svcs:Invoke"
        Resource = "${service.arn}/*"
      }]
    })
  }
}

output "prefix_list_id" {
  description = "ID of the AWS list with the addresses of Lattice in this Region. Allow it with prefix_list_id of network/security-group: inbound for the targets of a service, outbound for the clients."
  type        = string
  value       = data.aws_ec2_managed_prefix_list.lattice.id
}

output "resource_gateway_ids" {
  description = "Label of resource_gateways to its ID."
  type        = map(string)
  value       = { for key, gateway in aws_vpclattice_resource_gateway.this : key => gateway.id }
}

output "resource_gateway_arns" {
  description = "Label of resource_gateways to its ARN."
  type        = map(string)
  value       = { for key, gateway in aws_vpclattice_resource_gateway.this : key => gateway.arn }
}

output "resource_ids" {
  description = "Label of each resource to the ID of its resource configuration. Pass one to service_network.other_resources of another call in the same account."
  type        = map(string)
  value       = { for label, resource in aws_vpclattice_resource_configuration.this : label => resource.id }
  depends_on  = [aws_vpclattice_resource_configuration.member]
}

output "resource_arns" {
  description = "Label of each resource to the ARN of its resource configuration. Pass them to security/ram, to the Resource type of network/vpc-endpoint, and to service_network.other_resources in another account."
  type        = map(string)
  value       = { for label, resource in aws_vpclattice_resource_configuration.this : label => resource.arn }
  depends_on  = [aws_vpclattice_resource_configuration.member]
}

output "resource_dns_names" {
  description = "Resource label to the DNS name that AWS made in the service network of this call, also for service_network.other_resources, and <resource>/<network> for other_service_networks. It can be null for a group and for a database by ARN."
  type        = map(string)
  value = merge(
    { for key, association in aws_vpclattice_service_network_resource_association.this : key => one(association.dns_entry[*].domain_name) },
    { for key, association in aws_vpclattice_service_network_resource_association.other_resource : key => one(association.dns_entry[*].domain_name) },
    { for key, association in aws_vpclattice_service_network_resource_association.other_network : key => one(association.dns_entry[*].domain_name) },
  )
}

output "domain_verification_records" {
  description = "Label of domain_verifications to the TXT record that proves the domain, and its status at the last refresh: PENDING, VERIFIED or VERIFICATION_TIMED_OUT. Make the record yourself when route53 is not set."
  type        = map(object({ name = string, value = string, status = string }))
  value = {
    for label, verification in aws_vpclattice_domain_verification.this : label => {
      name   = local.verification_record_names[label]
      value  = verification.txt_record_value
      status = verification.status
    }
  }
}

output "log_group_names" {
  description = "Name of each log group, for metric filters, queries and observability/cloudwatch/export: service_network, the label of each service, and resource_gateways for all resources. Empty when access_logs.cloudwatch is off."
  type        = map(string)
  value       = { for key, group in module.log_group : key => group.name }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
