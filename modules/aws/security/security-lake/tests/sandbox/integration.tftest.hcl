provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "other"
  region = "us-west-2"
}

variables {
  application = "sl-sbx"
  environment = "dev"
  name        = "logs"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_kms_other" {
  state_key = "kms-other"

  providers = {
    aws = aws.other
  }

  module {
    source = "../kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "two_regions" {
  variables {
    kms_key_arn = run.setup_kms.arn
    retention   = { delete_after_days = 1 }

    other_regions = {
      us-west-2 = { kms_key_arn = run.setup_kms_other.arn, copy_to_main_region = true }
    }

    sources = {
      ROUTE53     = { accounts = [split(":", run.setup_kms.arn)[4]] }
      SH_FINDINGS = { accounts = [split(":", run.setup_kms.arn)[4]], regions = ["us-east-1"] }
    }

    custom_sources = {
      SBX = {
        principal     = split(":", run.setup_kms.arn)[4]
        external_id   = "sl-sbx-writer"
        event_classes = ["DNS_ACTIVITY"]
      }
    }
  }

  assert {
    condition     = length(output.bucket_arns) == 2 && alltrue([for region, arn in output.bucket_arns : startswith(split(":::", arn)[1], "aws-security-data-lake-${region}-")])
    error_message = "AWS must create a bucket in both Regions, with the name that the roles expect."
  }

  assert {
    condition     = strcontains(output.custom_sources["SBX-us-east-1"].location, "ext/SBX") && startswith(output.custom_sources["SBX-us-east-1"].role_arn, "arn:")
    error_message = "AWS must create the role and the folder of the custom source."
  }
}

run "subscribers" {
  variables {
    kms_key_arn = run.setup_kms.arn
    retention   = { delete_after_days = 2 }

    other_regions = {
      us-west-2 = { kms_key_arn = run.setup_kms_other.arn, copy_to_main_region = true }
    }

    sources = {
      ROUTE53     = { accounts = [split(":", run.setup_kms.arn)[4]] }
      SH_FINDINGS = { accounts = [split(":", run.setup_kms.arn)[4]], regions = ["us-east-1"] }
    }

    custom_sources = {
      SBX = {
        principal     = split(":", run.setup_kms.arn)[4]
        external_id   = "sl-sbx-writer"
        event_classes = ["DNS_ACTIVITY"]
      }
    }

    subscribers = {
      queue = {
        principal    = split(":", run.setup_kms.arn)[4]
        external_id  = "sl-sbx-queue"
        sources      = ["ROUTE53"]
        notification = {}
      }

      web = {
        principal    = split(":", run.setup_kms.arn)[4]
        external_id  = "sl-sbx-web"
        sources      = ["SH_FINDINGS"]
        notification = { https = { endpoint = "https://example.com/new-files" } }
      }
    }
  }

  assert {
    condition     = output.subscribers["queue"].endpoint != null && startswith(output.subscribers["queue"].role_arn, "arn:")
    error_message = "AWS must create the role and the queue of the subscriber."
  }

  assert {
    condition     = output.arn == run.two_regions.arn && output.bucket_arns == run.two_regions.bucket_arns
    error_message = "A new retention must keep the data lake and its buckets."
  }
}
