output "endpoint_ids" {
  description = "Endpoint IDs keyed by the endpoints label."
  value       = { for key, e in aws_vpc_endpoint.this : key => e.id }
}

output "endpoint_arns" {
  description = "Endpoint ARNs keyed by the endpoints label."
  value       = { for key, e in aws_vpc_endpoint.this : key => e.arn }
}

output "dns_entries" {
  description = "DNS entries keyed by the endpoints label. Interface endpoints publish the private DNS names here; Gateway endpoints have none. Unknown until apply."
  value       = { for key, e in aws_vpc_endpoint.this : key => e.dns_entry }
}

output "network_interface_ids" {
  description = "Network interface IDs keyed by the endpoints label (Interface endpoints only, empty for Gateway). Unknown until apply."
  value       = { for key, e in aws_vpc_endpoint.this : key => e.network_interface_ids }
}
