locals {
  environment   = "dev"
  account_id    = "111122223333"
  region        = "eu-west-1"
  state_bucket  = "platform-terraform-state-111122223333"
  state_region  = "eu-west-1"
  account_alias = "example-development"
  domain_name   = "development.example.com"

  # Only one Region of an account has what the whole account shares: IAM, S3, the trail, the zone and pipelines.
  main_region = true

  images                   = []
  image_reader_account_ids = []

  pipelines = {
    infrastructure = {
      subjects            = ["repo:example/shop-infra:environment:dev"]
      managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    }
  }

  watch                = ["cloudtrail", "config", "guardduty", "inspector", "security-hub"]
  record_changes_every = "day"
  history_days         = 90
}
