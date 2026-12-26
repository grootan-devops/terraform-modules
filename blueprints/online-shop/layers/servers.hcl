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
    subnet_ids         = { public = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], app = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"], database = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"] }
    security_group_ids = { servers = "sg-0123456789abcdef3" }
    alarm_topic_arn    = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "dns" {
  config_path = "${get_original_terragrunt_dir()}/../dns"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    internal_zone = { id = "Z0123456789ABCDEFGHI2", name = "internal.${local.env.domain_name}" }
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    key_arn      = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    files_bucket = { name = "files", arn = "arn:aws:s3:::files" }
    labels       = { id = "fs-0123456789abcdef0", arn = "arn:aws:elasticfilesystem:eu-west-1:111122223333:file-system/fs-0123456789abcdef0", access_point_id = "fsap-0123456789abcdef0" }
    backup       = { plan_id = "11111111-1111-4111-8111-111111111111", role_arn = "arn:aws:iam::111122223333:role/backup" }
  }
}

inputs = {
  subnet_ids             = dependency.network.outputs.subnet_ids
  security_group_ids     = dependency.network.outputs.security_group_ids
  alarm_topic_arn        = dependency.network.outputs.alarm_topic_arn
  internal_zone          = dependency.dns.outputs.internal_zone
  data_key_arn           = dependency.data.outputs.key_arn
  files_bucket           = dependency.data.outputs.files_bucket
  labels                 = dependency.data.outputs.labels
  backup                 = dependency.data.outputs.backup
  warehouse              = local.project.warehouse
  label_port             = local.project.label_port
  patch_schedule         = local.project.patch_schedule
  label_restart_schedule = local.project.label_restart_schedule
  connect_warehouse      = local.env.connect_warehouse
  label_server_type      = local.env.label_server_type
  alarms                 = local.env.alarms
  protect                = local.env.protect
}
