variables {
  application = "shop"
  environment = "dev"
  name        = "main"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_macie2_account" {
    defaults = { id = "macie-1", service_role = "arn:aws:iam::111122223333:role/aws-service-role/macie.amazonaws.com/AWSServiceRoleForAmazonMacie" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_macie2_account.this.status == "ENABLED" && aws_macie2_account.this.finding_publishing_frequency == "FIFTEEN_MINUTES" && output.id == "macie-1"
    error_message = "Macie must be on."
  }

  assert {
    condition     = length(aws_macie2_classification_job.this) + length(aws_macie2_custom_data_identifier.this) + length(aws_macie2_findings_filter.this) + length(aws_macie2_classification_export_configuration.this) + length(aws_macie2_member.this) + length(aws_macie2_organization_configuration.this) + length(aws_macie2_organization_admin_account.this) + length(aws_macie2_invitation_accepter.this) + length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "No paid job, and nothing else, by default."
  }
}

run "bucket_policy" {
  command = plan

  assert {
    condition     = output.bucket_policy_statements["MacieWrite"].conditions[0].values == tolist(["111122223333"]) && length(output.bucket_policy_statements) == 2
    error_message = "Only this account may write."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    enabled          = false
    update_minutes   = 360
    results_export   = { bucket_name = "results", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", prefix = "m" }
    data_identifiers = { number = { regex = "A[0-9]+", keywords = ["customer"], ignore_words = ["A0000"] }, plain = { regex = "B" } }
    jobs = {
      once  = { buckets = ["a-bucket"], buckets_of_accounts = { "444455556666" = ["b-bucket"] }, identifiers = ["number"] }
      day   = { buckets = ["a-bucket"], every = "day", scan_existing = false, prefixes = ["in/"], extensions = ["csv"], skip_prefixes = ["in/tmp/"], skip_extensions = ["png"] }
      week  = { bucket_tags = { Data = "x" }, every = "week", on_weekday = "FRIDAY", sample_percent = 10, paused = true }
      month = { buckets = ["a-bucket"], every = "month", on_day = 15 }
    }
    filters                    = { tests = { archive = true, criteria = { type = { eq = ["a"] }, "severity.score" = { lt = "2" } } } }
    delegated_admin_account_id = "444455556666"
    organization               = {}
    members                    = { partner = { account_id = "555566667777", email = "a@example.com", invite = true }, plain = { account_id = "666677778888", email = "b@example.com", enabled = false } }
    accept_invitation_from     = "777788889999"
    alerts                     = { ops = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }, high = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["personal_data"], only_high = true, enabled = false } }
  }

  assert {
    condition     = aws_macie2_account.this.status == "PAUSED" && aws_macie2_classification_job.this["once"].job_type == "ONE_TIME" && length(aws_macie2_classification_job.this["once"].s3_job_definition[0].bucket_definitions) == 2 && length(aws_macie2_classification_job.this["once"].custom_data_identifier_ids) == 1 && aws_macie2_classification_job.this["day"].schedule_frequency[0].daily_schedule && !aws_macie2_classification_job.this["day"].initial_run && aws_macie2_classification_job.this["week"].schedule_frequency[0].weekly_schedule == "FRIDAY" && aws_macie2_classification_job.this["week"].job_status == "USER_PAUSED" && aws_macie2_classification_job.this["month"].schedule_frequency[0].monthly_schedule == 15
    error_message = "Each job must have its time and its buckets."
  }

  assert {
    condition     = length(aws_macie2_classification_job.this["day"].s3_job_definition[0].scoping[0].includes[0].and) == 2 && length(aws_macie2_classification_job.this["day"].s3_job_definition[0].scoping[0].excludes[0].and) == 2 && length(aws_macie2_classification_job.this["once"].s3_job_definition[0].scoping) == 0 && aws_macie2_classification_job.this["week"].s3_job_definition[0].bucket_criteria[0].includes[0].and[0].tag_criterion[0].tag_values[0].key == "Data"
    error_message = "Files and tags must be chosen."
  }

  assert {
    condition     = aws_macie2_findings_filter.this["tests"].action == "ARCHIVE" && aws_macie2_custom_data_identifier.this["number"].maximum_match_distance == 50 && aws_macie2_classification_export_configuration.this[0].s3_destination[0].bucket_name == "results"
    error_message = "Filter, pattern and export."
  }

  assert {
    condition     = aws_macie2_organization_configuration.this[0].auto_enable && length(aws_macie2_organization_admin_account.this) == 1 && aws_macie2_member.this["plain"].status == "PAUSED" && aws_macie2_member.this["partner"].invite && length(aws_macie2_invitation_accepter.this) == 1
    error_message = "Organization and members."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["high"].event_pattern).detail.severity.description[0] == "High" && !can(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern).detail.severity) && length(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern).detail.type) == 2 && aws_cloudwatch_event_rule.alert["high"].state == "DISABLED"
    error_message = "Two alerts, one paused and only for high ones."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "alerts_key_fails" {
  command = plan

  variables {
    alerts = { X = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "update_minutes_fails" {
  command = plan

  variables {
    update_minutes = 30
  }

  expect_failures = [var.update_minutes]
}

run "results_export_fails" {
  command = plan

  variables {
    results_export = { bucket_name = "a-bucket", kms_key_arn = "alias/x" }
  }

  expect_failures = [var.results_export]
}

run "results_export_bucket_fails" {
  command = plan

  variables {
    results_export = { bucket_name = "A", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  }

  expect_failures = [var.results_export]
}

run "jobs_buckets_fails" {
  command = plan

  variables {
    jobs = { a = {} }
  }

  expect_failures = [var.jobs]
}

run "jobs_every_fails" {
  command = plan

  variables {
    jobs = { a = { buckets = ["a"], every = "hour" } }
  }

  expect_failures = [var.jobs]
}

run "jobs_identifiers_fails" {
  command = plan

  variables {
    jobs = { a = { buckets = ["a"], identifiers = ["x"] } }
  }

  expect_failures = [var.jobs]
}

run "data_identifiers_fails" {
  command = plan

  variables {
    data_identifiers = { a = { regex = "" } }
  }

  expect_failures = [var.data_identifiers]
}

run "data_identifiers_words_fails" {
  command = plan

  variables {
    data_identifiers = { a = { regex = "a", ignore_words = ["a"] } }
  }

  expect_failures = [var.data_identifiers]
}

run "filters_fails" {
  command = plan

  variables {
    filters = { a = { criteria = {} } }
  }

  expect_failures = [var.filters]
}

run "delegated_admin_account_id_fails" {
  command = plan

  variables {
    delegated_admin_account_id = "1"
  }

  expect_failures = [var.delegated_admin_account_id]
}

run "members_fails" {
  command = plan

  variables {
    members = { a = { account_id = "1", email = "a@example.com" } }
  }

  expect_failures = [var.members]
}

run "accept_invitation_from_fails" {
  command = plan

  variables {
    accept_invitation_from = "1"
  }

  expect_failures = [var.accept_invitation_from]
}

run "bucket_rules" {
  command   = apply
  state_key = "rules"

  variables {
    jobs = {
      shared = {
        bucket_tags      = { Data = "x" }
        bucket_accounts  = ["444455556666", "111122223333"]
        bucket_access    = ["public", "unknown"]
        bucket_sharing   = ["external"]
        skip_buckets     = ["website", "assets"]
        object_tags      = { Checked = "no" }
        skip_object_tags = { Kind = "test" }
        skip_prefixes    = ["tmp/"]
      }
    }
  }

  assert {
    condition = jsonencode([
      for rule in aws_macie2_classification_job.this["shared"].s3_job_definition[0].bucket_criteria[0].includes[0].and : { key = rule.simple_criterion[0].key, comparator = rule.simple_criterion[0].comparator, values = rule.simple_criterion[0].values } if length(rule.simple_criterion) > 0
      ]) == jsonencode([
      { key = "ACCOUNT_ID", comparator = "EQ", values = ["111122223333", "444455556666"] },
      { key = "S3_BUCKET_EFFECTIVE_PERMISSION", comparator = "EQ", values = ["PUBLIC", "UNKNOWN"] },
      { key = "S3_BUCKET_SHARED_ACCESS", comparator = "EQ", values = ["EXTERNAL"] },
    ])
    error_message = "Each rule must reach AWS in its words."
  }

  assert {
    condition     = length(aws_macie2_classification_job.this["shared"].s3_job_definition[0].bucket_criteria[0].includes[0].and) == 4 && aws_macie2_classification_job.this["shared"].s3_job_definition[0].bucket_criteria[0].includes[0].and[0].tag_criterion[0].tag_values[0].value == "x" && length(aws_macie2_classification_job.this["shared"].s3_job_definition[0].bucket_definitions) == 0
    error_message = "Tags and rules must work together."
  }

  assert {
    condition     = aws_macie2_classification_job.this["shared"].s3_job_definition[0].bucket_criteria[0].excludes[0].and[0].simple_criterion[0].key == "S3_BUCKET_NAME" && jsonencode(aws_macie2_classification_job.this["shared"].s3_job_definition[0].bucket_criteria[0].excludes[0].and[0].simple_criterion[0].values) == jsonencode(["assets", "website"])
    error_message = "The named buckets must be left out."
  }

  assert {
    condition     = aws_macie2_classification_job.this["shared"].s3_job_definition[0].scoping[0].includes[0].and[0].tag_scope_term[0].tag_values[0].key == "Checked" && aws_macie2_classification_job.this["shared"].s3_job_definition[0].scoping[0].includes[0].and[0].tag_scope_term[0].target == "S3_OBJECT" && length(aws_macie2_classification_job.this["shared"].s3_job_definition[0].scoping[0].excludes[0].and) == 2 && aws_macie2_classification_job.this["shared"].s3_job_definition[0].scoping[0].excludes[0].and[1].tag_scope_term[0].tag_values[0].value == "test"
    error_message = "Files must be chosen by their tags."
  }
}

run "bucket_rules_off" {
  command   = apply
  state_key = "rules"

  variables {
    jobs = { shared = { buckets = ["a-bucket"], bucket_accounts = null, bucket_access = null, bucket_sharing = null, skip_buckets = null, object_tags = null, skip_object_tags = null } }
  }

  assert {
    condition     = length(aws_macie2_classification_job.this["shared"].s3_job_definition[0].bucket_criteria) == 0 && length(aws_macie2_classification_job.this["shared"].s3_job_definition[0].scoping) == 0
    error_message = "Without rules a job must read only its named buckets."
  }
}

run "jobs_both_kinds_fails" {
  command = plan

  variables {
    jobs = { a = { buckets = ["a"], bucket_access = ["public"] } }
  }

  expect_failures = [var.jobs]
}

run "jobs_skip_buckets_fails" {
  command = plan

  variables {
    jobs = { a = { buckets = ["a"], skip_buckets = ["b"] } }
  }

  expect_failures = [var.jobs]
}

run "jobs_bucket_access_fails" {
  command = plan

  variables {
    jobs = { a = { bucket_access = ["open"] } }
  }

  expect_failures = [var.jobs]
}

run "jobs_bucket_sharing_fails" {
  command = plan

  variables {
    jobs = { a = { bucket_sharing = ["partner"] } }
  }

  expect_failures = [var.jobs]
}

run "jobs_bucket_accounts_fails" {
  command = plan

  variables {
    jobs = { a = { bucket_accounts = ["1"] } }
  }

  expect_failures = [var.jobs]
}
