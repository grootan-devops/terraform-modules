locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//services"
}

dependency "organization" {
  config_path = "${local.root}/envs/company/organization"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    organization = { id = "o-a1b2c3d4e5", arn = "arn:aws:organizations::${local.project.account_ids.company}:organization/o-a1b2c3d4e5" }
  }
}

dependency "hub" {
  config_path = "${get_original_terragrunt_dir()}/../hub"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    hub_ids         = { home = "tgw-0123456789abcdef0", second = "tgw-0123456789abcdef1" }
    pool_ids        = { home-shared = "ipam-pool-0123456789abcdef0", home-dev = "ipam-pool-0123456789abcdef1", home-prod = "ipam-pool-0123456789abcdef2", second-prod = "ipam-pool-0123456789abcdef3" }
    alarm_topic_arn = "arn:aws:sns:${local.env.region}:${local.env.account_id}:network-alarms"
  }
}

inputs = {
  organization          = dependency.organization.outputs.organization
  hub_ids               = dependency.hub.outputs.hub_ids
  pool_ids              = dependency.hub.outputs.pool_ids
  alarm_topic_arn       = dependency.hub.outputs.alarm_topic_arn
  account_ids           = local.project.account_ids
  second_region         = local.project.second_region
  address_plan          = local.project.address_plan
  parent_zone           = local.project.parent_zone
  shared_endpoints      = local.project.shared_endpoints
  images                = local.project.images
  network               = local.env.network
  members_ready         = local.env.members_ready
  log_retention_in_days = local.env.log_retention_in_days
}
