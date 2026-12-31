variable "sandbox_account_id" {
  type = string
}

provider "aws" {}

variables {
  application = "macie-sbx"
  environment = "dev"
  name        = "test"
}

run "macie" {
  variables {
    data_identifiers = { number = { regex = "SBX-[0-9]{8}", keywords = ["customer"] } }
    filters          = { low = { archive = true, criteria = { "severity.description" = { eq = ["Low"] } } } }

    jobs = {
      by-rules = {
        every            = "month"
        sample_percent   = 1
        bucket_tags      = { macie-sbx = "none" }
        bucket_accounts  = [var.sandbox_account_id]
        bucket_access    = ["not_public", "unknown"]
        bucket_sharing   = ["not_shared", "internal"]
        skip_buckets     = ["macie-sbx-none", "macie-sbx-also-none"]
        object_tags      = { kind = "sandbox" }
        skip_object_tags = { skip = "yes" }
      }
    }
  }

  assert {
    condition     = output.id != "" && length(output.data_identifier_ids) == 1
    error_message = "AWS must accept Macie, the pattern and the filter."
  }

  assert {
    condition     = output.job_ids["by-rules"] != "" && startswith(aws_macie2_classification_job.this["by-rules"].job_arn, "arn:")
    error_message = "AWS must accept a job that chooses buckets and files by rules."
  }
}

run "macie_has_no_change" {
  command = plan

  variables {
    data_identifiers = { number = { regex = "SBX-[0-9]{8}", keywords = ["customer"] } }
    filters          = { low = { archive = true, criteria = { "severity.description" = { eq = ["Low"] } } } }

    jobs = {
      by-rules = {
        every            = "month"
        sample_percent   = 1
        bucket_tags      = { macie-sbx = "none" }
        bucket_accounts  = [var.sandbox_account_id]
        bucket_access    = ["not_public", "unknown"]
        bucket_sharing   = ["not_shared", "internal"]
        skip_buckets     = ["macie-sbx-none", "macie-sbx-also-none"]
        object_tags      = { kind = "sandbox" }
        skip_object_tags = { skip = "yes" }
      }
    }
  }

  assert {
    condition     = output.job_ids["by-rules"] == run.macie.job_ids["by-rules"]
    error_message = "A second plan must keep the job. A new one reads and costs again."
  }
}

run "only_macie" {
  assert {
    condition     = output.id == run.macie.id && length(output.data_identifier_ids) == 0 && length(output.job_ids) == 0
    error_message = "Macie must stay when the rest goes."
  }
}
