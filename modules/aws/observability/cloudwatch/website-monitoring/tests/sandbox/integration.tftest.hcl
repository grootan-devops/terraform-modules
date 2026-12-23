provider "aws" {}

variables {
  application = "website-sbx"
  environment = "dev"
  name        = "test"
}

run "only_app_monitor" {
  state_key = "monitor"

  variables {
    app_monitors = { simple = { domains = ["example.com"] } }
  }

  assert {
    condition     = output.app_monitor_ids["simple"] != "" && length(output.log_group_names) == 0 && output.canary_role_arn == null
    error_message = "AWS must create an app monitor without an identity pool, a key or a bucket."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../../storage/s3"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
    bucket      = { force_destroy = true }
  }
}

run "every_feature" {
  variables {
    kms_key_arn         = run.setup_kms.arn
    artifact_bucket     = run.setup_bucket.name
    create_canary_group = true

    canaries = {
      once = {
        zip_file              = "tests/sandbox/canary.zip"
        schedule              = "rate(0 minute)"
        environment_variables = { BASE_URL = "https://example.com" }
      }
      stopped = {
        zip_file          = "tests/sandbox/canary.zip"
        runtime           = "puppeteer"
        schedule          = "cron(0 8 ? * MON-FRI *)"
        tracing           = true
        max_retries       = 1
        memory_in_mb      = 1024
        ephemeral_storage = 2048
        enabled           = false
      }
    }

    app_monitors = {
      site = {
        domains          = ["example.com", "*.example.com", "localhost"]
        allow_cookies    = true
        tracing          = true
        excluded_pages   = ["https://example.com/admin"]
        favorite_pages   = ["https://example.com/"]
        custom_events    = true
        copy_to_logs     = true
        extended_metrics = true
      }
    }

    alarms = { create = true }
  }

  assert {
    condition     = length(output.canary_arns) == 2 && startswith(output.canary_runtime_versions["once"], "syn-nodejs-playwright-") && startswith(output.canary_runtime_versions["stopped"], "syn-nodejs-puppeteer-")
    error_message = "AWS must accept both canaries on the newest runtimes."
  }

  assert {
    condition     = output.canary_group_arn != null && output.log_group_names["site"] != "" && length(output.alarm_arns) == 3
    error_message = "AWS must create the group, the log group, the alarm of the canary that runs and both alarms of the site."
  }
}

run "guest_policy" {
  state_key = "role"

  module {
    source = "../../../security/iam/role"
  }

  variables {
    trusted_services = ["lambda.amazonaws.com"]
    inline_policies  = { rum = { json = run.every_feature.guest_policies["site"] } }
  }

  assert {
    condition     = output.arn != ""
    error_message = "IAM must accept the guest policy."
  }
}
