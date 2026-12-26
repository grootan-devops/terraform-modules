output "key_arn" {
  description = "Key of all data. Who reads or writes it needs kms:Decrypt and kms:GenerateDataKey; the policies below have both."
  type        = string
  value       = module.key.arn
}

output "database" {
  description = "Address and login of the database, through the proxy when there is one."
  type        = object({ id = string, arn = string, host = string, port = number, connect_policy_json = string })
  value = {
    id                  = module.database.id
    arn                 = module.database.arn
    host                = module.database.proxy == null ? module.database.endpoint : module.database.proxy.endpoint
    port                = module.database.port
    connect_policy_json = module.database.proxy == null ? module.database.connect_policy_json : module.database.proxy.connect_policy_json
  }
}

output "cache" {
  description = "Address and login of the cache."
  type        = object({ name = string, host = string, port = number, user = string, connect_policy_json = string })
  value = {
    name                = module.cache.id
    host                = module.cache.endpoint
    port                = module.cache.port
    user                = module.cache.user_names["shop"]
    connect_policy_json = module.cache.connect_policy_json["shop"]
  }
}

output "tables" {
  description = "products, stock and best-sellers: the DynamoDB tables, and the policies to read and write them."
  type        = map(object({ name = string, arn = string, stream_arn = string, reader_policy_json = string, writer_policy_json = string }))
  value = {
    for label, table in module.table : label => {
      name               = table.name
      arn                = table.arn
      stream_arn         = table.stream_arn
      reader_policy_json = table.reader_policy_json
      writer_policy_json = table.writer_policy_json
    }
  }
}

output "invoices_bucket" {
  description = "Bucket with the invoices of the customers."
  type        = object({ name = string, arn = string, reader_policy_json = string, writer_policy_json = string })
  value       = { name = module.invoices.name, arn = module.invoices.arn, reader_policy_json = module.invoices.reader_policy_json, writer_policy_json = module.invoices.writer_policy_json }
}

output "files_bucket" {
  description = "Bucket with landing/, suppliers/, code/ and quarantine/."
  type        = object({ name = string, arn = string })
  value       = { name = module.files.name, arn = module.files.arn }
}

output "lake" {
  description = "Table bucket with the namespaces bronze, silver and gold."
  type        = object({ name = string, arn = string })
  value       = { name = module.lake.name, arn = module.lake.arn }
}

output "labels" {
  description = "File system with the labels of the warehouse."
  type        = object({ id = string, arn = string, access_point_id = string })
  value       = { id = module.labels.id, arn = module.labels.arn, access_point_id = module.labels.access_point_ids["labels"] }
}

output "clicks" {
  description = "Stream for the clicks of the customers."
  type        = object({ name = string, arn = string, producer_policy_json = string })
  value       = { name = module.clicks.name, arn = module.clicks.arn, producer_policy_json = module.clicks.producer_policy_json }
}

output "invoice_queue" {
  description = "Queue with the paid orders that wait for their invoice."
  type        = object({ arn = string, dead_letter_arn = string })
  value       = { arn = module.invoice_queue.arn, dead_letter_arn = module.invoice_queue.dead_letter_arn }
}

output "events" {
  description = "Event bus of the shop."
  type        = object({ arn = string, publisher_policy_json = string })
  value       = { arn = module.events.arn, publisher_policy_json = module.events.publisher_policy_json }
}

output "mail" {
  description = "Sender of the shop."
  type        = object({ from = string, configuration_set = string, invoice_template = string, sender_policy_json = string })
  value = {
    from               = "Shop <orders@${var.domain_name}>"
    configuration_set  = module.mail.configuration_set_name
    invoice_template   = module.mail.template_names["invoice"]
    sender_policy_json = module.mail.sender_policy_json
  }
}

output "customers" {
  description = "Login of the customers. arn goes to WAF and to the APIs, issuer_url and client_id to whoever checks a token. supplier_scope is what the token of a supplier must have."
  type        = object({ id = string, arn = string, issuer_url = string, client_id = string, sign_in_domain = string, supplier_scope = string })
  value = {
    id             = module.customers.id
    arn            = module.customers.arn
    issuer_url     = module.customers.issuer_url
    client_id      = module.customers.client_ids["shop"]
    sign_in_domain = module.customers.sign_in_domain
    supplier_scope = "${local.supplier_api}/write"
  }
}

output "order_rights" {
  description = "Store with the rules who may see which order, and the policy to ask it."
  type        = object({ id = string, ask_policy_json = string })
  value = {
    id = module.order_rights.id
    ask_policy_json = jsonencode({
      Version = "2012-10-17"
      Statement = [
        { Effect = "Allow", Action = ["verifiedpermissions:IsAuthorizedWithToken", "verifiedpermissions:BatchIsAuthorizedWithToken"], Resource = [module.order_rights.arn] },
        { Effect = "Allow", Action = ["kms:Decrypt"], Resource = [module.key.arn], Condition = { StringEquals = { "kms:ViaService" = "verifiedpermissions.${local.region}.amazonaws.com" } } },
      ]
    })
  }
}

output "backup" {
  description = "Plan that keeps a backup of each day, for what later layers add."
  type        = object({ plan_id = string, role_arn = string })
  value       = { plan_id = module.backup.plan_ids["daily"], role_arn = module.backup.role_arn }
}
