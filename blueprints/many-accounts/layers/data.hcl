locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//data"
}

dependency "watch" {
  # Another account: copies of the backups go to the security account, in both Regions.
  config_path = "${local.root}/envs/security/watch"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    vault_arns = { home = "arn:aws:backup:${local.project.home_region}:${local.project.account_ids.security}:backup-vault:copies", second = "arn:aws:backup:${local.project.second_region}:${local.project.account_ids.security}:backup-vault:copies" }
  }
}

dependency "base" {
  config_path = "${get_original_terragrunt_dir()}/../base"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    alarm_topic_arn = "arn:aws:sns:${local.env.region}:${local.env.account_id}:alarms"
  }
}

inputs = {
  copy_region     = local.env.two_regions ? local.project.second_region : null
  copy_vault_arns = local.env.two_regions ? dependency.watch.outputs.vault_arns : {}
  alarm_topic_arn = dependency.base.outputs.alarm_topic_arn
  backup_days     = local.env.backup_days
  alarms          = local.env.alarms
  protect         = local.env.protect
}
