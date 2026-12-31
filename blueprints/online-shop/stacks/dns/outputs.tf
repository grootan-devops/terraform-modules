output "internal_zone" {
  description = "Private zone, for names that only our network and the warehouse can find."
  type        = object({ id = string, name = string })
  value       = { id = module.internal_zone.id, name = "internal.${var.domain_name}" }
}

output "inbound_addresses" {
  description = "Addresses that the DNS server of the warehouse asks for names of the private zone. Empty without a warehouse."
  type        = list(string)
  value       = try(module.resolver.endpoint_ip_addresses["inbound"], [])
}
