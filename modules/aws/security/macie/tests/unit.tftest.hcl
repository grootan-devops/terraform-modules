mock_provider "aws" {
  mock_resource "aws_macie2_account" {
    defaults = {
      id     = "111122223333"
      status = "ENABLED"
    }
  }

  mock_resource "aws_macie2_classification_job" {
    defaults = {
      id = "abcdef0123456789abcdef0123456789"
    }
  }

  mock_resource "aws_macie2_classification_export_configuration" {
    defaults = {
      id = "111122223333"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

variables {
  application         = "shop"
  environment         = "dev"
  name                = "sensitive"
  kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  findings_bucket_arn = "arn:aws:s3:::shop-dev-macie-findings"
}

# ---------------------------------------------------------------------------
# Defaults: account enabled, export derived from the ARN, no jobs
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_macie2_account.this.status == "ENABLED" && aws_macie2_account.this.finding_publishing_frequency == "FIFTEEN_MINUTES"
    error_message = "The Macie account must be enabled with 15-minute publishing by default."
  }

  assert {
    condition     = aws_macie2_classification_export_configuration.this.s3_destination[0].bucket_name == "shop-dev-macie-findings" && aws_macie2_classification_export_configuration.this.s3_destination[0].key_prefix == "macie-findings"
    error_message = "The export must go to the bucket named in findings_bucket_arn under macie-findings."
  }

  assert {
    condition     = output.bucket_policy_statements["MaciePutFindings"].resource_suffixes == ["/macie-findings/*"]
    error_message = "The put statement must follow findings_key_prefix."
  }

  assert {
    condition     = length(aws_macie2_classification_job.this) == 0
    error_message = "No jobs are created when classification_jobs is empty."
  }
}

# ---------------------------------------------------------------------------
# One ONE_TIME and one SCHEDULED job with sampling
# ---------------------------------------------------------------------------

run "jobs" {
  command = apply

  variables {
    classification_jobs = {
      initial-scan = {
        job_type            = "ONE_TIME"
        account_id          = "111122223333"
        bucket_names        = ["shop-dev-orders"]
        sampling_percentage = 50
      }
      weekly-scan = {
        job_type     = "SCHEDULED"
        account_id   = "111122223333"
        bucket_names = ["shop-dev-uploads"]
        schedule = {
          frequency  = "WEEKLY"
          weekly_day = "FRIDAY"
        }
      }
    }
  }

  assert {
    condition     = aws_macie2_classification_job.this["initial-scan"].name == "shop-dev-sensitive-initial-scan" && aws_macie2_classification_job.this["initial-scan"].sampling_percentage == 50
    error_message = "A job is named <rendered name>-<key> and keeps its sampling."
  }

  assert {
    condition     = aws_macie2_classification_job.this["weekly-scan"].job_type == "SCHEDULED"
    error_message = "A SCHEDULED job must keep its type."
  }
}

run "scheduled_without_schedule_fails" {
  command = plan

  variables {
    classification_jobs = {
      broken = {
        job_type     = "SCHEDULED"
        account_id   = "111122223333"
        bucket_names = ["shop-dev-uploads"]
      }
    }
  }

  expect_failures = [var.classification_jobs]
}

run "bad_findings_bucket_arn_fails" {
  command = plan

  variables {
    findings_bucket_arn = "arn:aws:s3:::shop-dev-macie-findings/macie-findings"
  }

  expect_failures = [var.findings_bucket_arn]
}
