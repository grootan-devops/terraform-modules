locals {
  environment  = "dev"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "dev-inbox.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  # The zip with the Dockerfile of the checker, in the releases bucket. A new release has a new name.
  checker_code = "checker/1.0.0.zip"

  pipeline_role_arns = {}
  take_jobs          = false
  receive_mail       = false

  protect                = false
  alarms                 = false
  alarm_email            = null
  tracing                = false
  log_retention_in_days  = 3
  log_archive_days       = 30
  mail_days              = 7
  old_file_versions_days = 7
  file_cache_days        = 3

  network = {
    cidr_block     = "10.10.0.0/16"
    zones          = ["eu-west-1a", "eu-west-1b"]
    endpoint_zones = 1
  }

  # ID, not name, of the zone with the scratch files. S3 Express exists only in some zones.
  scratch_zone = {
    id = "euw1-az1"
  }

  functions = {
    opener   = { memory_size = 512, max_copies = 2 }
    splitter = { memory_size = 1024, max_copies = 2 }
    reader   = { memory_size = 1024, max_copies = 2 }
  }
}
