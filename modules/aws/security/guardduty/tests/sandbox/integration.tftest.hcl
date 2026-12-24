provider "aws" {}

variables {
  application = "guardduty-sbx"
  environment = "dev"
  name        = "test"
}

run "detector" {
  variables {
    features = { s3_events = true }
    filters  = { low = { archive = true, criteria = { severity = { less_than = "4" } } } }
  }

  assert {
    condition     = can(regex("^[0-9a-f]{32}$", output.id)) && length(aws_guardduty_detector_feature.this) == 6
    error_message = "AWS must accept the detector, the extras and the filter."
  }
}

run "extras_off" {
  assert {
    condition     = aws_guardduty_detector_feature.this["S3_DATA_EVENTS"].status == "DISABLED"
    error_message = "The paid extra must be off again."
  }
}
