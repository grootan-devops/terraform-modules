output "load_balancer_arn" {
  description = "Load balancer of this Region, for the entrance of both Regions."
  type        = string
  value       = module.load_balancer.arn
}

output "partner_service_name" {
  description = "What a partner company enters to ask for its private way. Null without partners."
  type        = string
  value       = one(module.partner_service[*].service_name)
}
