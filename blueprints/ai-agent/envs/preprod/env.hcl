locals {
  environment  = "preprod"
  account_id   = "111122223333"
  region       = "eu-central-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-central-1"

  model                = "eu.anthropic.claude-sonnet-5-5"
  limits               = { steps = 50, tokens = 100000 }
  memory_days          = 30
  read_documents_every = "day"

  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  tracing               = true
  log_retention_in_days = 30
}
