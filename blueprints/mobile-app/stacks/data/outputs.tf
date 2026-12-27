output "database" {
  description = "Where the database is, and the rights to connect: as a normal user, and as admin."
  type        = object({ host = string, connect_policy_json = string, admin_connect_policy_json = string })
  value = {
    host                      = module.database.private_endpoint
    connect_policy_json       = module.database.connect_policy_json
    admin_connect_policy_json = module.database.admin_connect_policy_json
  }
}

output "database_id" {
  description = "ID of the database, for the command that turns on point-in-time recovery."
  type        = string
  value       = module.database.id
}

output "login" {
  description = "Who signs in the users, and the ID of each app that they use."
  type        = object({ user_pool_id = string, user_pool_arn = string, issuer_url = string, sign_in_domain = string, client_ids = map(string) })
  value = {
    user_pool_id   = module.login.id
    user_pool_arn  = module.login.arn
    issuer_url     = module.login.issuer_url
    sign_in_domain = module.login.sign_in_domain
    client_ids     = module.login.client_ids
  }
}

output "releases_bucket" {
  description = "Bucket for the releases of the admin page, and the right to upload them."
  type        = object({ name = string, writer_policy_json = string })
  value       = { name = module.releases.ready.name, writer_policy_json = module.releases.writer_policy_json }
}
