provider "aws" {}

variables {
  application = "ses-sbx"
  environment = "dev"
  name        = "email"
  identity    = "ses-sbx.example.com"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      ses = {
        principals = { Service = ["ses.amazonaws.com"] }
        actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:*:*:ses-sbx-dev-events"] }]
      }
    }
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../sns"
  }

  variables {
    name        = "events"
    kms_key_arn = run.setup_kms.arn

    policy_statements = {
      Ses = {
        actions            = ["SNS:Publish"]
        service_principals = ["ses.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:ses:*:${split(":", run.setup_kms.arn)[4]}:configuration-set/ses-sbx-dev-email"] }]
      }
    }
  }
}

run "defaults" {
  assert {
    condition     = endswith(output.arn, ":identity/ses-sbx.example.com") && output.configuration_set_name == "ses-sbx-dev-email"
    error_message = "AWS must create the identity and the configuration set."
  }

  assert {
    condition     = alltrue([for key in ["dkim_1", "dkim_2", "dkim_3"] : endswith(output.dns_records[key].name, "._domainkey.ses-sbx.example.com") && endswith(output.dns_records[key].records[0], ".amazonses.com")])
    error_message = "Cloud Control must return the three DKIM records."
  }
}

run "features" {
  variables {
    mail_from = { domain = "bounce.ses-sbx.example.com" }
    alarms    = { create = true }
    templates = { hello = { subject = "Hello {{name}}", text = "Hello {{name}}" } }
    tenants   = ["one"]

    event_destinations = {
      problems = { sns = { topic_arn = run.setup_topic.arn } }
      rules    = { event_bridge = true }
      tags     = { cloudwatch = { campaign = { default_value = "none" } } }
    }
  }

  assert {
    condition     = length(aws_sesv2_configuration_set_event_destination.this) == 3 && aws_cloudcontrolapi_resource.template["hello"].id == "ses-sbx-dev-email-hello"
    error_message = "AWS must take the event destinations and the template."
  }

  assert {
    condition     = length(aws_sesv2_tenant_resource_association.this) == 3 && length(output.alarm_arns) == 2
    error_message = "AWS must take the tenant and the alarms."
  }
}

run "features_off_again" {
  assert {
    condition     = length(aws_sesv2_tenant.this) == 0 && output.id == "ses-sbx.example.com"
    error_message = "Only the identity and its configuration set must stay."
  }
}
