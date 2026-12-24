provider "aws" {
  region = "us-east-1"
}

variables {
  application = "pt-sbx"
  environment = "dev"
  name        = "main"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../kms"
  }

  variables {
    name                    = "patching"
    deletion_window_in_days = 7
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../../integration/sns"
  }

  variables {
    name        = "alerts"
    kms_key_arn = run.setup_kms.arn
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../../storage/s3/standard"
  }

  variables {
    name          = "output"
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
  }
}

run "setup_documents" {
  state_key = "documents"

  module {
    source = "../node-management"
  }

  variables {
    name = "steps"

    documents = {
      hello = { content = "schemaVersion: '2.2'\ndescription: Say hello\nmainSteps:\n  - action: aws:runShellScript\n    name: hello\n    inputs:\n      runCommand:\n        - echo hello\n" }
      sale  = { type = "ChangeCalendar", content = "BEGIN:VCALENDAR\r\nPRODID:-//AWS//Change Calendar 1.0//EN\r\nVERSION:2.0\r\nX-CALENDAR-TYPE:DEFAULT_OPEN\r\nX-WR-CALDESC:Test\r\nBEGIN:VTODO\r\nDTSTAMP:20261201T000000Z\r\nUID:test@example.com\r\nSUMMARY:Test\r\nEND:VTODO\r\nEND:VCALENDAR\r\n" }
    }
  }
}

run "everything" {
  variables {
    patching = {
      targets          = { tags = { pt-sbx = ["none"] } }
      install_schedule = "cron(0 2 ? * SUN *)"
      calendars        = [run.setup_documents.document_arns["sale"]]
      hooks            = { before_install = run.setup_documents.document_names["hello"] }
      output           = { bucket_name = run.setup_bucket.id, prefix = "patching/", kms_key_arn = run.setup_kms.arn }
    }

    patch_baselines = {
      linux   = { operating_system = "AMAZON_LINUX_2023", default = true, rules = [{ filters = { CLASSIFICATION = ["Security"], SEVERITY = ["Critical"] }, approve_after_days = 3 }], rejected_patches = ["mysql*"] }
      ubuntu  = { operating_system = "UBUNTU", rules = [{ filters = { PRIORITY = ["Required"] } }] }
      windows = { operating_system = "WINDOWS", rules = [{ filters = { MSRC_SEVERITY = ["Critical"] } }] }
    }

    alerts = { team = { sns_topic_arn = run.setup_topic.arn } }
  }

  assert {
    condition     = length(output.association_ids) == 2 && alltrue([for id in values(output.patch_baseline_ids) : startswith(id, "pb-")]) && length(jsondecode(output.patch_baselines_json)) == 3
    error_message = "AWS must accept the scan, the installation and the baselines."
  }

  assert {
    condition     = startswith(aws_cloudwatch_event_rule.alert["team"].arn, "arn:")
    error_message = "AWS must accept the event pattern."
  }
}

run "only_scan" {
  variables {
    patching = { targets = { tags = { pt-sbx = ["none"] } } }
  }

  assert {
    condition     = output.association_ids == tomap({ scan = run.everything.association_ids["scan"] }) && length(output.patch_baseline_ids) == 0
    error_message = "The scan must stay when everything else goes, also the default baseline."
  }
}
