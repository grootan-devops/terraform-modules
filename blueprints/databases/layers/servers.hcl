locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//servers"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database_subnet_ids = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"]
    alarm_topic_arn     = "arn:aws:sns:eu-west-1:111122223333:alarms"
    database_security_group_ids = {
      postgres       = "sg-0123456789abcdef1"
      postgres-proxy = "sg-0123456789abcdef2"
      documents      = "sg-0123456789abcdef3"
      graph          = "sg-0123456789abcdef4"
      memory         = "sg-0123456789abcdef5"
    }
  }
}

dependency "secrets" {
  config_path = "${get_original_terragrunt_dir()}/../secrets"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    main_user_secret_arns = {
      postgres  = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:postgres-main-user-AbCdEf"
      documents = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:documents-main-user-AbCdEf"
    }
  }
}

inputs = {
  uses                  = local.project.uses
  subnet_ids            = dependency.network.outputs.database_subnet_ids
  security_group_ids    = dependency.network.outputs.database_security_group_ids
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  main_user_secret_arns = dependency.secrets.outputs.main_user_secret_arns
  postgres              = local.env.postgres
  documents             = local.env.documents
  graph                 = local.env.graph
  memory                = local.env.memory
  backup_days           = local.env.backup_days
  log_retention_in_days = local.env.log_retention_in_days
  protect_data          = local.env.protect
  alarms                = local.env.alarms
}
