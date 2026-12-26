output "office_name" {
  description = "Name of the back office, for programs in the network of prod."
  type        = string
  value       = "office.${var.internal_zone.name}"
}
