output "items" {
  description = "The table items and its cache, null without the word in uses. cache_endpoint is for the DAX client. An app that reads and writes through the cache needs both cache policies. The table policies are for calls without the cache."
  type = object({
    table                    = string
    cache_endpoint           = string
    cache_reader_policy_json = string
    cache_writer_policy_json = string
    table_reader_policy_json = string
    table_writer_policy_json = string
  })
  value = one([for index, table in module.items : {
    table                    = table.name
    cache_endpoint           = module.items_cache[index].endpoint
    cache_reader_policy_json = module.items_cache[index].reader_policy_json
    cache_writer_policy_json = module.items_cache[index].writer_policy_json
    table_reader_policy_json = table.reader_policy_json
    table_writer_policy_json = table.writer_policy_json
  }])
}

output "wide_tables" {
  description = "The keyspace, null without the word in uses. The writer may also read."
  type        = object({ keyspace = string, reader_policy_json = string, writer_policy_json = string })
  value       = one([for db in module.wide_tables : { keyspace = db.id, reader_policy_json = db.reader_policy_json, writer_policy_json = db.writer_policy_json }])
}
