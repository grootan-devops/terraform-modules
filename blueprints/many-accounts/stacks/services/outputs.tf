output "dns_profile_ids" {
  description = "Names for all networks of a Region: home and second."
  type        = object({ home = string, second = string })
  value       = { home = module.dns.id, second = module.dns_second.id }
}

output "internal_zone" {
  description = "Private zone that every network of the company finds."
  type        = object({ id = string, name = string })
  value       = { id = module.names.id, name = "internal.${var.parent_zone.name}" }
}

output "shared_apps" {
  description = "Network of shared services, only in the home Region: its ARN, the address of the check of postal addresses, and the policy to call it."
  type        = object({ arn = string, check_address_url = string, client_policy_json = string })
  value = {
    arn                = module.shared_apps.service_network_arn
    check_address_url  = "https://${module.shared_apps.service_dns_names["check-address"]}"
    client_policy_json = module.shared_apps.client_policies_json["check-address"]
  }
}

output "image_urls" {
  description = "Repository to its address in the home Region. In the second Region only the Region in the address differs."
  type        = map(string)
  value       = module.images.repository_urls
}
