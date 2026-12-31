output "ids" {
  description = "Endpoint ID by key. Pass a GatewayLoadBalancer endpoint ID to the module that routes to it, and an ID to accept_connections of network/vpc-endpoint-service or to an aws:SourceVpce condition."
  type        = map(string)
  value       = { for key, endpoint in aws_vpc_endpoint.this : key => endpoint.id }
}

output "arns" {
  description = "Endpoint ARN by key."
  type        = map(string)
  value       = { for key, endpoint in aws_vpc_endpoint.this : key => endpoint.arn }
}

output "dns_entries" {
  description = "DNS names and hosted zone IDs of each endpoint by key, for alias records in a private zone."
  type        = map(list(object({ dns_name = string, hosted_zone_id = string })))
  value = {
    for key, endpoint in aws_vpc_endpoint.this : key => [
      for entry in endpoint.dns_entry : { dns_name = entry.dns_name, hosted_zone_id = entry.hosted_zone_id }
    ]
  }
}

output "security_group_id" {
  description = "ID of the security group that the module made for the endpoints. Null when you gave ids or no endpoint needs one."
  type        = string
  value       = one(module.security_group[*].id)
}

output "instance_connect_endpoint_arn" {
  description = "ARN of the EC2 Instance Connect endpoint, for an ec2-instance-connect:OpenTunnel statement. Null when instance_connect is null."
  type        = string
  value       = one(aws_ec2_instance_connect_endpoint.this[*].arn)
}

output "instance_connect_security_group_id" {
  description = "ID of the security group that the module made for the EC2 Instance Connect endpoint. Allow it in the group of the instances. Null without one."
  type        = string
  value       = one(module.instance_connect_security_group[*].id)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "data_endpoint_addresses" {
  description = "Label of opensearch_endpoints and redshift_endpoints to the address for your apps. A pipeline keeps the address of its owner."
  type        = map(string)
  value = merge(
    { for label, endpoint in aws_opensearch_vpc_endpoint.this : label => endpoint.endpoint },
    { for label, endpoint in aws_redshift_endpoint_access.this : label => endpoint.address },
  )
}
