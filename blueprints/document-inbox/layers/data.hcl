locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//data"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    subnet_ids_by_zone      = { "eu-west-1a" = "subnet-0123456789abcdef0", "eu-west-1b" = "subnet-0123456789abcdef1" }
    files_security_group_id = "sg-0123456789abcdef1"
    alarm_topic_arn         = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

inputs = {
  subnet_ids_by_zone      = dependency.network.outputs.subnet_ids_by_zone
  files_security_group_id = dependency.network.outputs.files_security_group_id
  alarm_topic_arn         = dependency.network.outputs.alarm_topic_arn
  scratch_zone_id         = local.env.scratch_zone.id
  longest_run_seconds     = local.project.longest_run_seconds
  mail_days               = local.env.mail_days
  old_file_versions_days  = local.env.old_file_versions_days
  log_archive_days        = local.env.log_archive_days
  file_cache_days         = local.env.file_cache_days
  alarms                  = local.env.alarms
  protect_data            = local.env.protect
}
