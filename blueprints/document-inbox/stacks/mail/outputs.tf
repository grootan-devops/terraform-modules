output "mail_server" {
  description = "Name of the mail server, for a test before the MX record is there."
  type        = string
  value       = module.inbox.hostname
}

output "addresses" {
  description = "Addresses that take documents."
  type        = list(string)
  value       = [for mailbox in var.mailboxes : "${mailbox}@${var.domain_name}"]
}
