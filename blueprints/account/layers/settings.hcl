locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//settings"
}

inputs = {
  account_alias     = local.env.account_alias
  backup_services   = local.env.backup_services
  data_lake         = local.project.data_lake
  uses              = local.project.uses
  sms_monthly_limit = local.env.sms_monthly_limit
  lake_admin_arns   = local.env.lake_admin_arns
  lake_key_arns     = local.env.lake_key_arns
  main_region       = local.env.main_region
}
