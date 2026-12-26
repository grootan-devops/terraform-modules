output "office_address" {
  description = "Private address of the back office, for its name in the network account."
  type        = string
  value       = module.office.private_ip
}
