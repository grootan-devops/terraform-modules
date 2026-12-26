locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//jobs"
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    files           = { name = "lake-files", arn = "arn:aws:s3:::lake-files" }
    lake            = { name = "lake", arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }
    key_arn         = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

inputs = {
  files                 = dependency.data.outputs.files
  lake                  = dependency.data.outputs.lake
  data_key_arn          = dependency.data.outputs.key_arn
  alarm_topic_arn       = dependency.data.outputs.alarm_topic_arn
  schedule              = local.project.schedule
  gold_queries          = local.project.gold_queries
  jobs                  = local.env.jobs
  run_triggers          = local.env.run_triggers
  max_scan_gb           = local.env.max_scan_gb
  protect               = local.env.protect
  tracing               = local.env.tracing
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
}
