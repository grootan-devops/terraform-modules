locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//entrance"
}

dependency "base" {
  config_path = "${get_original_terragrunt_dir()}/../base"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    zone = { id = "Z0123456789ABCDEFGHI4", name = "shop.example.com", name_servers = ["ns-1.awsdns-01.com", "ns-2.awsdns-02.net"] }
  }
}

dependency "app" {
  config_path = "${get_original_terragrunt_dir()}/../app"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    load_balancer_arn = "arn:aws:elasticloadbalancing:${local.project.home_region}:${local.env.account_id}:loadbalancer/app/app/0123456789abcdef"
  }
}

dependency "second_app" {
  # Same account, two Regions.
  config_path = "${local.root}/envs/${local.env.environment}-${local.project.second_region}/app"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    load_balancer_arn = "arn:aws:elasticloadbalancing:${local.project.second_region}:${local.env.account_id}:loadbalancer/app/app/0123456789abcdef"
  }
}

inputs = {
  zone = dependency.base.outputs.zone
  load_balancers = {
    (local.project.home_region)   = { arn = dependency.app.outputs.load_balancer_arn, traffic_percentage = local.env.home_traffic }
    (local.project.second_region) = { arn = dependency.second_app.outputs.load_balancer_arn, traffic_percentage = local.env.second_traffic }
  }
}
