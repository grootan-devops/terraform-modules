mock_provider "aws" {
  mock_resource "aws_oam_sink" {
    defaults = {
      arn  = "arn:aws:oam:us-east-1:111122223333:sink/0123abcd-1234-5678-90ab-cdef01234567"
      id   = "arn:aws:oam:us-east-1:111122223333:sink/0123abcd-1234-5678-90ab-cdef01234567"
      name = "platform-prod-monitoring"
    }
  }

  mock_resource "aws_oam_link" {
    defaults = {
      arn = "arn:aws:oam:us-east-1:444455556666:link/abcd1234-0000-1111-2222-333344445555"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "444455556666"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }
}

variables {
  application = "platform"
  environment = "prod"
  name        = "monitoring"
}

# ---------------------------------------------------------------------------
# Defaults: nothing is created
# ---------------------------------------------------------------------------

run "defaults_create_nothing" {
  command = plan

  assert {
    condition     = length(aws_oam_sink.this) == 0 && length(aws_oam_link.this) == 0 && length(aws_oam_sink_policy.this) == 0
    error_message = "With no switches on, no OAM resource may be planned."
  }
}

# ---------------------------------------------------------------------------
# Sink with listed source accounts
# ---------------------------------------------------------------------------

run "sink_with_accounts" {
  command = apply

  variables {
    sink = {
      create             = true
      source_account_ids = ["111122223333", "444455556666"]
    }
  }

  assert {
    condition     = aws_oam_sink.this["this"].name == "platform-prod-monitoring"
    error_message = "The sink name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = length(aws_oam_sink_policy.this) == 1
    error_message = "A sink policy must be created when source accounts are listed."
  }

  assert {
    condition     = !strcontains(aws_oam_sink_policy.this["this"].policy, "aws:PrincipalOrgID")
    error_message = "No organization condition may appear unless source_org_id is set."
  }

  assert {
    condition     = output.sink_arn == "arn:aws:oam:us-east-1:111122223333:sink/0123abcd-1234-5678-90ab-cdef01234567"
    error_message = "sink_arn must be the sink ARN."
  }
}

run "sink_with_org" {
  command = apply

  variables {
    sink = {
      create        = true
      source_org_id = "o-a1b2c3d4e5"
    }
  }

  assert {
    condition     = strcontains(aws_oam_sink_policy.this["this"].policy, "aws:PrincipalOrgID")
    error_message = "source_org_id must render the aws:PrincipalOrgID condition."
  }
}

# ---------------------------------------------------------------------------
# Link in a source account
# ---------------------------------------------------------------------------

run "link_defaults" {
  command = apply

  variables {
    link = {
      create   = true
      sink_arn = "arn:aws:oam:us-east-1:111122223333:sink/0123abcd-1234-5678-90ab-cdef01234567"
    }
  }

  assert {
    condition     = aws_oam_link.this["this"].resource_types == toset(["AWS::CloudWatch::Metric", "AWS::Logs::LogGroup"])
    error_message = "The default link shares metrics and log groups."
  }

  assert {
    condition     = length(output.link_arns) == 1 && output.link_arns["444455556666"] != null
    error_message = "link_arns must be keyed by the source account ID."
  }

  assert {
    condition     = aws_oam_link.this["this"].tags.ManagedBy == "Terraform"
    error_message = "The link must carry the mandatory tags."
  }
}

# ---------------------------------------------------------------------------
# Negative tests: plan-time validation (standard 8.9)
# ---------------------------------------------------------------------------

run "reject_bad_account_id" {
  command = plan

  variables {
    sink = {
      create             = true
      source_account_ids = ["12345"]
    }
  }

  expect_failures = [var.sink]
}

run "reject_bad_org_id" {
  command = plan

  variables {
    sink = {
      create        = true
      source_org_id = "a1b2c3d4e5"
    }
  }

  expect_failures = [var.sink]
}

run "reject_sink_without_principal" {
  command = plan

  variables {
    sink = {
      create = true
    }
  }

  expect_failures = [var.sink]
}

run "reject_unknown_resource_type" {
  command = plan

  variables {
    link = {
      create         = true
      sink_arn       = "arn:aws:oam:us-east-1:111122223333:sink/0123abcd"
      resource_types = ["AWS::EC2::Instance"]
    }
  }

  expect_failures = [var.link]
}

run "reject_bad_sink_arn" {
  command = plan

  variables {
    link = {
      create   = true
      sink_arn = "111122223333"
    }
  }

  expect_failures = [var.link]
}

run "reject_log_filter_without_log_group_type" {
  command = plan

  variables {
    link = {
      create           = true
      sink_arn         = "arn:aws:oam:us-east-1:111122223333:sink/0123abcd"
      resource_types   = ["AWS::CloudWatch::Metric"]
      log_group_filter = "LogGroupName LIKE 'prod-%'"
    }
  }

  expect_failures = [var.link]
}

run "reject_metric_filter_without_metric_type" {
  command = plan

  variables {
    link = {
      create         = true
      sink_arn       = "arn:aws:oam:us-east-1:111122223333:sink/0123abcd"
      resource_types = ["AWS::Logs::LogGroup"]
      metric_filter  = "Namespace IN ('AWS/Lambda')"
    }
  }

  expect_failures = [var.link]
}

run "reject_bad_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}
