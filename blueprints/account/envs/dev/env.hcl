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

  # Only for programs outside AWS that cannot use a role, such as a scanner in a warehouse. Empty when you have none: {}.
  outside_programs = {
    read-exports = {
      programs    = ["warehouse-scanner"]
      from_ranges = ["203.0.113.0/24"]
      allow = {
        ReadFiles = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::example-dev-exports/*"] }
        UseKey    = { actions = ["kms:Decrypt"], resources = ["arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"] }
      }
    }
  }

  # Licenses that you bought outside AWS, and how your contract counts them. Empty when you have none: {}.
  licenses = {
    sql-server = {
      counting_type = "vCPU"
      count         = 8
      rules         = { minimumVcpus = "4" }
      image_arns    = {}
    }
  }

  # With text-messages in uses: most US dollars a month for all SMS of this account and Region. A new account may not have more than 1.
  sms_monthly_limit = 1

  # With data_lake: who may grant rights on tables, and the keys of the lakes. Empty leaves the rights to IAM.
  lake_admin_arns = []
  lake_key_arns   = {}

  # AWS Backup has other services in other Regions. When a plan wants to remove a name, add it. When the apply names one, set it to null.
  backup_services = { Timestream = true }

  # More that costs by use: detective, macie.
  watch                = ["cloudtrail", "config", "guardduty", "inspector", "security-hub"]
  record_changes_every = "day"
  history_days         = 90
}
