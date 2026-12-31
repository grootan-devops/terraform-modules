locals {
  environment  = "preprod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "preprod-inbox.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  # The zip with the Dockerfile of the checker, in the releases bucket. A new release has a new name.
  checker_code = "checker/1.0.0.zip"

  pipeline_role_arns = {}
  take_jobs          = false
  receive_mail       = false

  protect                = true
  alarms                 = true
  alarm_email            = "ops@example.com"
  tracing                = true
  log_retention_in_days  = 30
  log_archive_days       = 365
  mail_days              = 30
  old_file_versions_days = 30
  file_cache_days        = 30

  network = {
    cidr_block     = "10.30.0.0/16"
    zones          = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    endpoint_zones = 1
  }

  # ID, not name, of the zone with the scratch files. S3 Express exists only in some zones.
  scratch_zone = {
    id = "euw1-az1"
  }

  functions = {
    opener   = { memory_size = 512, max_copies = 5 }
    splitter = { memory_size = 1024, max_copies = 5 }
    reader   = { memory_size = 1024, max_copies = 20 }
  }
}
