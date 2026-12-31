output "postgres" {
  description = "PostgreSQL, null without the word in uses. The policy lets a role log in as the user app, directly and not through the proxy."
  type        = object({ endpoint = string, port = number, database = string, user = string, connect_policy_json = string })
  value       = one([for db in module.postgres : { endpoint = db.endpoint, port = db.port, database = "app", user = "app", connect_policy_json = db.connect_policy_json }])
}

output "postgres_proxy" {
  description = "The proxy of PostgreSQL, null without the word in uses. The policy lets a role log in as the user app."
  type        = object({ endpoint = string, port = number, connect_policy_json = string })
  value       = one([for proxy in module.postgres_proxy : { endpoint = proxy.endpoint, port = proxy.port, connect_policy_json = proxy.user_connect_policy_json["app"] }])
}

output "documents" {
  description = "DocumentDB, null without the word in uses. url is without user and password."
  type        = object({ url = string, endpoint = string, reader_endpoint = string, port = number })
  value       = one([for db in module.documents : { url = db.connection_url, endpoint = db.endpoint, reader_endpoint = db.reader_endpoint, port = db.port }])
}

output "graph" {
  description = "Neptune, null without the word in uses. The writer may also read."
  type        = object({ endpoint = string, reader_endpoint = string, port = number, reader_policy_json = string, writer_policy_json = string })
  value       = one([for db in module.graph : { endpoint = db.endpoint, reader_endpoint = db.reader_endpoint, port = db.port, reader_policy_json = db.reader_policy_json, writer_policy_json = db.writer_policy_json }])
}

output "memory" {
  description = "MemoryDB, null without the word in uses. user is the name for the login, and the policy lets a role log in with it."
  type        = object({ endpoint = string, port = number, user = string, connect_policy_json = string })
  value       = one([for db in module.memory : { endpoint = db.endpoint, port = db.port, user = db.user_names["app"], connect_policy_json = db.connect_policy_json["app"] }])
}
