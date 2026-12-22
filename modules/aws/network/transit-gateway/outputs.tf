output "id" {
  description = "Transit gateway ID."
  value       = aws_ec2_transit_gateway.this.id
}

output "arn" {
  description = "Transit gateway ARN."
  value       = aws_ec2_transit_gateway.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name> (the Name tag)."
  value       = local.rendered_name
}

output "route_table_ids" {
  description = "Transit gateway route table IDs, keyed by the route_tables key."
  value       = { for key, table in aws_ec2_transit_gateway_route_table.this : key => table.id }
}

output "vpc_attachment_ids" {
  description = "VPC attachment IDs, keyed by the vpc_attachments key."
  value       = { for key, attachment in aws_ec2_transit_gateway_vpc_attachment.this : key => attachment.id }
}

output "ram_resource_share_arn" {
  description = "ARN of the RAM resource share, or null when ram.create is false."
  value       = one([for share in aws_ram_resource_share.this : share.arn])
}
