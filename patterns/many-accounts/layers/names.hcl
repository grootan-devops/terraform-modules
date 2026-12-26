locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//names"
}

dependency "services" {
  config_path = "${get_original_terragrunt_dir()}/../services"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    internal_zone = { id = "Z0123456789ABCDEFGHI2", name = "internal.${local.project.parent_zone.name}" }
  }
}

dependency "dev_base" {
  # The accounts own their domains, and only tell their name servers.
  config_path = "${local.root}/envs/dev/base"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    zone = { id = "Z0123456789ABCDEFGHI3", name = "dev-shop.example.com", name_servers = ["ns-1.awsdns-01.com", "ns-2.awsdns-02.net"] }
  }
}

dependency "prod_base" {
  config_path = "${local.root}/envs/prod/base"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    zone = { id = "Z0123456789ABCDEFGHI4", name = "shop.example.com", name_servers = ["ns-1.awsdns-01.com", "ns-2.awsdns-02.net"] }
  }
}

dependency "office" {
  config_path = "${local.root}/envs/prod/office"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    office_address = "10.9.16.10"
  }
}

inputs = {
  parent_zone   = local.project.parent_zone
  internal_zone = dependency.services.outputs.internal_zone
  account_zones = {
    dev  = dependency.dev_base.outputs.zone
    prod = dependency.prod_base.outputs.zone
  }
  office_address = dependency.office.outputs.office_address
}
