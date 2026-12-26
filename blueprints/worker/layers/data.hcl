locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//data"
}

inputs = {
  longest_job_seconds    = local.project.longest_job_seconds
  incoming_files_days    = local.env.incoming_files_days
  old_file_versions_days = local.env.old_file_versions_days
  protect_data           = local.env.protect
  alarms                 = local.env.alarms
  alarm_email            = local.env.alarm_email
}
