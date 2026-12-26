locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//settings"
}

inputs = {
  account_alias = local.env.account_alias
  data_lake     = local.project.data_lake
  main_region   = local.env.main_region
}
