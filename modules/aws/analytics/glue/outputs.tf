output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the catalog, job logs and S3 writes, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "database_names" {
  description = "Catalog database names keyed by the catalog_databases key."
  value       = { for key, database in aws_glue_catalog_database.this : key => database.name }
}

output "security_configuration_name" {
  description = "Name of the security configuration that encrypts crawler and job logs and S3 writes."
  value       = aws_glue_security_configuration.this.name
}

output "crawler_names" {
  description = "Crawler names keyed by the crawlers key."
  value       = { for key, crawler in aws_glue_crawler.this : key => crawler.name }
}

output "crawler_arns" {
  description = "Crawler ARNs keyed by the crawlers key."
  value       = { for key, crawler in aws_glue_crawler.this : key => crawler.arn }
}

output "job_names" {
  description = "Job names keyed by the jobs key."
  value       = { for key, job in aws_glue_job.this : key => job.name }
}

output "job_arns" {
  description = "Job ARNs keyed by the jobs key."
  value       = { for key, job in aws_glue_job.this : key => job.arn }
}

output "connection_names" {
  description = "Connection names keyed by the connections key."
  value       = { for key, connection in aws_glue_connection.this : key => connection.name }
}

output "connection_arns" {
  description = "Connection ARNs keyed by the connections key."
  value       = { for key, connection in aws_glue_connection.this : key => connection.arn }
}
