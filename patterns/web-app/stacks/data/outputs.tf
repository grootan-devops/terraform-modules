output "database_arn" {
  description = "ARN of the database, for aws rds-data execute-statement."
  type        = string
  value       = module.database.arn
}

output "database_endpoint" {
  description = "Address of the database, for reading and writing."
  type        = string
  value       = module.database.endpoint
}

output "database_reader_endpoint" {
  description = "Address for reading only."
  type        = string
  value       = module.database.reader_endpoint
}

output "database_port" {
  description = "Port of the database."
  type        = number
  value       = module.database.port
}

output "database_connect_policy_json" {
  description = "Lets a role log in to the database as the user app."
  type        = string
  value       = module.database.connect_policy_json
}

output "uploads_bucket" {
  description = "Name of the bucket for files, and the right to use them."
  type        = object({ name = string, writer_policy_json = string })
  value       = { name = module.uploads.name, writer_policy_json = module.uploads.writer_policy_json }
}
