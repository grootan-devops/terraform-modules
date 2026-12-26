locals {
  environment  = "dev"
  account_id   = "111122223333"
  region       = "eu-central-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-central-1"

  model                = "eu.anthropic.claude-haiku-5-5"
  limits               = { steps = 20, tokens = 20000 }
  memory_days          = 7
  read_documents_every = "week"

  protect               = false
  alarms                = false
  alarm_email           = null
  tracing               = false
  log_retention_in_days = 3
}
