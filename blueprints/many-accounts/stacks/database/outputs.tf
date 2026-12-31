output "database" {
  description = "Address for writing, address for reading near by, port, and the policies to log in as shop: here, and in the second Region also where the writer is."
  type        = object({ writer_host = string, reader_host = string, port = number, connect_policies_json = map(string) })
  value = {
    writer_host = local.is_second ? var.first_database.writer_host : local.writer_host
    reader_host = module.database.reader_endpoint
    port        = module.database.port
    connect_policies_json = merge(
      { own = module.database.connect_policy_json },
      local.is_second ? { first = var.first_database.connect_policy_json } : {},
    )
  }
}

output "global_database" {
  description = "What the second Region needs to join. Null without two Regions."
  type        = object({ global_id = string, region = string, writer_host = string, connect_policy_json = string })
  value = var.global_database != "first" ? null : {
    global_id           = module.database.global_id
    region              = local.region
    writer_host         = local.writer_host
    connect_policy_json = module.database.connect_policy_json
  }
}
