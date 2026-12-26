output "label_server_id" {
  description = "Server of the label program, for Session Manager. Null without a warehouse."
  type        = string
  value       = one(module.labels[*].id)
}

output "restart_document" {
  description = "Document that starts the label program again by hand. Null without a warehouse."
  type        = string
  value       = local.create ? module.care[0].document_names["restart-labels"] : null
}
