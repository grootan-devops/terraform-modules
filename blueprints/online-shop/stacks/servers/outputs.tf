output "label_server_id" {
  description = "Server of the label program, for Session Manager. Null without a warehouse."
  type        = string
  value       = one(module.labels[*].id)
}
