output "mails_bucket" {
  description = "Bucket with whole mails."
  type        = object({ arn = string, reader_policy_json = string })
  value       = { arn = module.mails.arn, reader_policy_json = module.mails.reader_policy_json }
}

output "documents_bucket" {
  description = "Bucket with checked files and results. Another app reads the results with reader_policy_json."
  type        = object({ name = string, arn = string, reader_policy_json = string, writer_policy_json = string })
  value       = { name = module.documents.name, arn = module.documents.arn, reader_policy_json = module.documents.reader_policy_json, writer_policy_json = module.documents.writer_policy_json }
}

output "scratch_bucket" {
  description = "Fast bucket for pictures of pages."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  value       = { name = module.scratch.id, reader_policy_json = module.scratch.reader_policy_json, writer_policy_json = module.scratch.writer_policy_json }
}

output "releases_bucket" {
  description = "Bucket for the code of the checker. Your pipeline writes there with writer_policy_json."
  type        = object({ name = string, writer_policy_json = string })
  value       = { name = module.releases.ready.name, writer_policy_json = module.releases.writer_policy_json }
}

output "logs_bucket_arn" {
  description = "Bucket for logs that stay long."
  type        = string
  value       = module.logs.ready.arn
}

output "queues" {
  description = "The queues of the three steps."
  type        = map(object({ arn = string, url = string, producer_policy_json = string }))
  value = {
    for name, queue in { mails = module.mails_queue, documents = module.documents_queue, pages = module.pages_queue } : name => {
      arn                      = queue.arn, url = queue.url, producer_policy_json = queue.producer_policy_json
    }
  }
}

output "file_access_point_arns" {
  description = "Entrances of the file system: checked and results."
  type        = map(string)
  value       = module.files.access_point_arns
}

output "key_arn" {
  description = "KMS key of the files and queues."
  type        = string
  value       = module.key.arn
}
