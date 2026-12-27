output "search" {
  description = "OpenSearch, null without the word in uses. The policies open the door, and the admin also gives each role its rights inside. dashboards opens only from this network."
  type        = object({ endpoint = string, dashboards = string, admin_role_arn = string, reader_policy_json = string, writer_policy_json = string })
  value = one([for index, domain in module.search : {
    endpoint           = domain.endpoint
    dashboards         = domain.dashboard_url
    admin_role_arn     = module.admin_role[index].arn
    reader_policy_json = domain.reader_policy_json
    writer_policy_json = domain.writer_policy_json
  }])
}
