provider "aws" {}

variables {
  application = "guardduty-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    encryption    = "aws_key"
    force_destroy = true

    files = {
      "trusted.txt" = { content = "198.51.100.0/24\noffice.example.com\n" }
      "bad.txt"     = { content = "203.0.113.7\nbad.example.com\n*.worse.example.com\n${sha256("bad")}\n" }
    }
  }
}

run "detector" {
  variables {
    trusted_entity_lists = { offices = { location = "s3://${run.setup_bucket.ready.name}/${keys(run.setup_bucket.file_versions)[1]}" } }
    threat_entity_lists  = { bad = { location = "s3://${run.setup_bucket.ready.name}/${keys(run.setup_bucket.file_versions)[0]}" } }
    features             = { s3_events = true }
    filters              = { low = { archive = true, criteria = { severity = { less_than = "4" } } } }
  }

  assert {
    condition     = can(regex("^[0-9a-f]{32}$", output.id)) && length(aws_guardduty_detector_feature.this) == 6
    error_message = "AWS must accept the detector, the extras and the filter."
  }

  assert {
    condition     = alltrue([for list in aws_cloudcontrolapi_resource.entity_list : contains(["ACTIVATING", "ACTIVE"], jsondecode(list.properties).Status)])
    error_message = "GuardDuty must read and activate both lists."
  }
}

run "extras_off" {
  assert {
    condition     = aws_guardduty_detector_feature.this["S3_DATA_EVENTS"].status == "DISABLED"
    error_message = "The paid extra must be off again."
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.entity_list) == 0
    error_message = "AWS must delete both lists."
  }
}
