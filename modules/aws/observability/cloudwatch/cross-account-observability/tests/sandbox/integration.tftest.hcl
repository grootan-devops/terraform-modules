provider "aws" {}

provider "aws" {
  alias = "source"

  assume_role {
    role_arn = var.sandbox_source_role_arn
  }
}

variable "sandbox_source_role_arn" {
  type = string
}

variables {
  application = "oam-sbx"
  environment = "dev"
  name        = "test"
}

run "sink" {
  state_key = "sink"

  variables {
    sink = {
      allowed_sources = [split(":", var.sandbox_source_role_arn)[4]]
      share           = ["metrics", "logs", "traces", "application_signals", "application_insights", "internet_monitors"]
    }
  }

  assert {
    condition     = can(regex(":oam:.*:sink/", output.sink_arn))
    error_message = "AWS must accept the sink and its policy."
  }
}

run "link" {
  state_key = "link"

  providers = {
    aws = aws.source
  }

  variables {
    links = {
      monitoring = {
        sink_arn         = run.sink.sink_arn
        share            = ["metrics", "logs", "traces", "application_signals"]
        log_group_filter = "LogGroupName LIKE '/oam-sbx/%'"
        metric_filter    = "Namespace IN ('AWS/SQS', 'AWS/Lambda')"
      }
    }
  }

  assert {
    condition     = can(regex(":oam:.*:link/", output.link_arns["monitoring"])) && aws_oam_link.this["monitoring"].label != ""
    error_message = "The sink must accept the link of the other account, with both filters."
  }
}
