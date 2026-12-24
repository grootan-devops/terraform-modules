provider "aws" {
  region = "us-east-1"
}

variables {
  application = "ac-sbx"
  environment = "dev"
  name        = "settings"

  environments = {
    web = {}
  }

  strategies = {
    now = { duration_minutes = 0, growth_percent = 100, bake_minutes = 0 }
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    name        = "alerts"
    kms_key_arn = run.setup_kms.arn
  }
}

run "first" {
  variables {
    kms_key_arn = run.setup_kms.arn

    profiles = {
      limits = {
        hosted      = { content = jsonencode({ max_items = 1 }), version_label = "a" }
        json_schema = jsonencode({ "$schema" = "http://json-schema.org/draft-04/schema#", type = "object", required = ["max_items"] })
        deploy_to   = { web = { strategy = "now" } }
      }

      switches = {
        type      = "feature_flags"
        hosted    = { content = jsonencode({ version = "1", flags = { fast = { name = "Fast" } }, values = { fast = { enabled = true } } }) }
        deploy_to = { web = { strategy = "now" } }
      }

      flags = {
        type      = "feature_flags"
        hosted    = { content = jsonencode({ version = "1", flags = { new = { name = "New" } }, values = { new = { enabled = false } } }), changed_by_hand = true }
        deploy_to = { web = { strategy = "now" } }
      }
    }

    alerts = {
      problems = { sns_topic_arn = run.setup_topic.arn }
    }
  }

  assert {
    condition     = can(regex("^[a-z0-9]{4,7}$", output.id)) && length(output.profile_ids) == 3 && length(output.environment_ids) == 1
    error_message = "AWS must create the application, the profiles and the environment."
  }

  assert {
    condition     = aws_appconfig_deployment.this["limits/web"].configuration_version == "1" && aws_appconfig_deployment.first["flags/web"].configuration_version == "1" && aws_appconfig_deployment.this["limits/web"].kms_key_arn == run.setup_kms.arn
    error_message = "Both first versions must be deployed, one after the other, with your key."
  }
}

run "again" {
  variables {
    kms_key_arn = run.setup_kms.arn

    profiles = {
      limits = {
        hosted      = { content = jsonencode({ max_items = 1 }), version_label = "a" }
        json_schema = jsonencode({ "$schema" = "http://json-schema.org/draft-04/schema#", type = "object", required = ["max_items"] })
        deploy_to   = { web = { strategy = "now" } }
      }

      switches = {
        type      = "feature_flags"
        hosted    = { content = jsonencode({ version = "1", flags = { fast = { name = "Fast" } }, values = { fast = { enabled = true } } }) }
        deploy_to = { web = { strategy = "now" } }
      }

      flags = {
        type      = "feature_flags"
        hosted    = { content = jsonencode({ version = "1", flags = { new = { name = "New" } }, values = { new = { enabled = false } } }), changed_by_hand = true }
        deploy_to = { web = { strategy = "now" } }
      }
    }

    alerts = {
      problems = { sns_topic_arn = run.setup_topic.arn }
    }
  }

  assert {
    condition     = output.id == run.first.id && aws_appconfig_hosted_configuration_version.this["switches"].version_number == 1 && aws_appconfig_deployment.this["switches/web"].configuration_version == "1"
    error_message = "The same input must change nothing, although AWS adds _createdAt and _updatedAt to the flags."
  }
}

run "new_content" {
  variables {
    kms_key_arn = run.setup_kms.arn

    profiles = {
      limits = {
        hosted      = { content = jsonencode({ max_items = 2 }), version_label = "b" }
        json_schema = jsonencode({ "$schema" = "http://json-schema.org/draft-04/schema#", type = "object", required = ["max_items"] })
        deploy_to   = { web = { strategy = "now" } }
      }

      switches = {
        type      = "feature_flags"
        hosted    = { content = jsonencode({ version = "1", flags = { fast = { name = "Fast" } }, values = { fast = { enabled = true } } }) }
        deploy_to = { web = { strategy = "now" } }
      }

      flags = {
        type      = "feature_flags"
        hosted    = { content = jsonencode({ version = "1", flags = {}, values = {} }), changed_by_hand = true }
        deploy_to = { web = { strategy = "now" } }
      }
    }

    extensions = {
      tell = {
        notify     = { ON_DEPLOYMENT_COMPLETE = run.setup_topic.arn }
        parameters = { team = "orders" }
        attach_to  = ["application", "environment/web"]
      }
    }
  }

  assert {
    condition     = output.id == run.first.id && aws_appconfig_deployment.this["limits/web"].configuration_version == "2"
    error_message = "New content must make version 2 and deploy it in the same apply."
  }

  assert {
    condition     = aws_appconfig_deployment.first["flags/web"].configuration_version == "1"
    error_message = "Flags that people change must stay as they are."
  }
}

run "sources" {
  state_key = "sources"

  variables {
    name        = "sources"
    encryption  = "aws_key"
    kms_key_arn = null
    strategies  = {}

    profiles = {
      hours = {
        parameter = { arn = "arn:aws:ssm:us-east-1:${split(":", run.setup_kms.arn)[4]}:parameter/ac-sbx/hours" }
      }
    }
  }

  assert {
    condition     = startswith(output.retrieval_role_arn, "arn:") && endswith(aws_appconfig_configuration_profile.this["hours"].location_uri, "parameter/ac-sbx/hours")
    error_message = "AWS must accept a parameter by its ARN and give the same address back."
  }
}
