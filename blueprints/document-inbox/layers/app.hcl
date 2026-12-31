locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//app"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    subnet_ids                  = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    functions_security_group_id = "sg-0123456789abcdef0"
    checker_security_group_id   = "sg-0123456789abcdef2"
    alarm_topic_arn             = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    mails_bucket     = { arn = "arn:aws:s3:::mails", reader_policy_json = "{}" }
    documents_bucket = { name = "documents", arn = "arn:aws:s3:::documents", reader_policy_json = "{}", writer_policy_json = "{}" }
    scratch_bucket   = { name = "scratch--euw1-az1--x-s3", reader_policy_json = "{}", writer_policy_json = "{}" }
    releases_bucket  = { name = "releases", writer_policy_json = "{}" }
    queues = {
      mails     = { arn = "arn:aws:sqs:eu-west-1:111122223333:mails", url = "https://sqs.eu-west-1.amazonaws.com/111122223333/mails", producer_policy_json = "{}" }
      documents = { arn = "arn:aws:sqs:eu-west-1:111122223333:documents", url = "https://sqs.eu-west-1.amazonaws.com/111122223333/documents", producer_policy_json = "{}" }
      pages     = { arn = "arn:aws:sqs:eu-west-1:111122223333:pages", url = "https://sqs.eu-west-1.amazonaws.com/111122223333/pages", producer_policy_json = "{}" }
    }
    file_access_point_arns = { checked = "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0", results = "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef1" }
    key_arn                = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
}

inputs = {
  subnet_ids                  = dependency.network.outputs.subnet_ids
  functions_security_group_id = dependency.network.outputs.functions_security_group_id
  checker_security_group_id   = dependency.network.outputs.checker_security_group_id
  alarm_topic_arn             = dependency.network.outputs.alarm_topic_arn
  data_key_arn                = dependency.data.outputs.key_arn
  queues                      = dependency.data.outputs.queues
  mails_reader_policy_json    = dependency.data.outputs.mails_bucket.reader_policy_json
  documents_bucket            = dependency.data.outputs.documents_bucket
  scratch_bucket              = dependency.data.outputs.scratch_bucket
  file_access_point_arns      = dependency.data.outputs.file_access_point_arns
  releases_bucket_name        = dependency.data.outputs.releases_bucket.name
  checker_code                = local.env.checker_code
  runtime                     = local.project.runtime
  functions                   = local.env.functions
  longest_run_seconds         = local.project.longest_run_seconds
  take_jobs                   = local.env.take_jobs
  pipeline_role_arns          = local.env.pipeline_role_arns
  tracing                     = local.env.tracing
  alarms                      = local.env.alarms
  log_retention_in_days       = local.env.log_retention_in_days
  protect                     = local.env.protect
}
