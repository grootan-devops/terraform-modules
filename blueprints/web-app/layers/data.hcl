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
    database_subnet_ids        = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"]
    database_security_group_id = "sg-0123456789abcdef2"
    alarm_topic_arn            = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "secrets" {
  config_path = "${get_original_terragrunt_dir()}/../secrets"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database_password_secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:database-main-user-AbCdEf"
  }
}

inputs = {
  database_subnet_ids          = dependency.network.outputs.database_subnet_ids
  database_security_group_id   = dependency.network.outputs.database_security_group_id
  alarm_topic_arn              = dependency.network.outputs.alarm_topic_arn
  database_password_secret_arn = dependency.secrets.outputs.database_password_secret_arn
  database                     = local.env.database
  old_file_versions_days       = local.env.old_file_versions_days
  protect_data                 = local.env.protect
  alarms                       = local.env.alarms
}
