locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//app"
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    jobs_queue      = { arn = "arn:aws:sqs:eu-west-1:111122223333:jobs", url = "https://sqs.eu-west-1.amazonaws.com/111122223333/jobs", producer_policy_json = "{}" }
    incoming_bucket = { name = "incoming", reader_policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}", writer_policy_json = "{}" }
    results_bucket  = { name = "results", reader_policy_json = "{}", writer_policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
    key_arn         = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

inputs = {
  jobs_queue            = dependency.data.outputs.jobs_queue
  incoming_bucket       = dependency.data.outputs.incoming_bucket
  results_bucket        = dependency.data.outputs.results_bucket
  data_key_arn          = dependency.data.outputs.key_arn
  alarm_topic_arn       = dependency.data.outputs.alarm_topic_arn
  longest_job_seconds   = local.project.longest_job_seconds
  schedules             = local.project.schedules
  worker                = local.env.worker
  take_jobs             = local.env.take_jobs
  run_schedules         = local.env.run_schedules
  pipeline_role_arns    = local.env.pipeline_role_arns
  tracing               = local.env.tracing
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
