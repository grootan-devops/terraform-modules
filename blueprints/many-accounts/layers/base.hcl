locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))

  # Things that exist once in each Region have the names home and second.
  side = local.env.region == local.project.home_region ? "home" : "second"
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//base"
}

dependency "hub" {
  # Another account: the hub and the addresses are in the network account.
  config_path = "${local.root}/envs/network/hub"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    hub_ids  = { home = "tgw-0123456789abcdef0", second = "tgw-0123456789abcdef1" }
    pool_ids = { home-shared = "ipam-pool-0123456789abcdef0", home-dev = "ipam-pool-0123456789abcdef1", home-prod = "ipam-pool-0123456789abcdef2", second-prod = "ipam-pool-0123456789abcdef3" }
  }
}

dependency "services" {
  config_path = "${local.root}/envs/network/services"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    dns_profile_ids = { home = "rp-0123456789abcdef", second = "rp-0123456789abcde0" }
    shared_apps     = { arn = "arn:aws:vpc-lattice:${local.env.region}:${local.project.account_ids.network}:servicenetwork/sn-0123456789abcdef0", check_address_url = "https://check-address-0123456789abcdef0.7d67968.vpc-lattice-svcs.eu-west-1.on.aws", client_policy_json = "{}" }
  }
}

dependency "watch" {
  config_path = "${local.root}/envs/security/watch"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    sink_arns = { home = "arn:aws:oam:${local.project.home_region}:${local.project.account_ids.security}:sink/11111111-1111-4111-8111-111111111111", second = "arn:aws:oam:${local.project.second_region}:${local.project.account_ids.security}:sink/22222222-2222-4222-8222-222222222222" }
  }
}

inputs = {
  hub_id         = dependency.hub.outputs.hub_ids[local.side]
  pool_id        = dependency.hub.outputs.pool_ids[local.env.address_pool]
  dns_profile_id = dependency.services.outputs.dns_profile_ids[local.side]
  sink_arn       = dependency.watch.outputs.sink_arns[local.side]

  # The shared apps are only in the home Region: such a network ends at the border of its Region.
  shared_apps = local.side == "home" ? { arn = dependency.services.outputs.shared_apps.arn } : null

  network            = local.env.network
  company_cidr_block = local.project.address_plan.company
  domain_name        = try(local.env.domain_name, null)
  members_ready      = local.env.members_ready
  app_port           = local.project.app_port
  office_port        = local.project.office_port
  office_cidr_block  = try(local.env.office_network.cidr_block, null)

  # The second Region writes into the database of the first one, over both hubs.
  first_database_cidr_block = local.env.global_database == "second" ? local.project.address_plan.home_prod : null
  database_guests = merge(
    local.env.global_database == "first" ? { second = local.project.address_plan.second_prod } : {},
    try({ office = local.env.office_network.cidr_block }, {}),
  )

  alarm_email           = local.env.alarm_email
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
