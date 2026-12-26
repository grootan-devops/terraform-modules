output "ip_addresses" {
  description = "Fixed addresses of the shop, for partners that allow only known ones."
  type        = list(string)
  value       = module.accelerator.ip_addresses
}
