provider "aws" {
  region = "us-east-1"
}

variables {
  application         = "login-sbx"
  environment         = "dev"
  name                = "main"
  deletion_protection = false
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../kms"
  }

  variables {
    name                    = "login"
    deletion_window_in_days = 7
    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:log-group:/aws/vendedlogs/cognito/login-sbx-*"] }]
      }
    }
  }
}

run "essentials" {
  variables {
    kms_key_arn       = run.setup_kms.arn
    custom_attributes = { team = { max = 64 }, size = { type = "Number" } }
    apis              = { orders = { scopes = { read = "Read orders" } } }
    domain            = { prefix = "login-sbx-${substr(sha256(run.setup_kms.arn), 0, 12)}" }
    user_pool_logs    = { create = true }

    clients = {
      web    = { callback_urls = ["https://example.com/callback"] }
      server = { secret = true, callback_urls = ["https://example.com/callback"] }
      job    = { type = "machine", secret = true, scopes = ["orders/read"] }
    }

    groups        = { support = { role = {} } }
    identity_pool = { clients = ["web", "server"], principal_tags = { user = "sub" } }
  }

  assert {
    condition     = startswith(output.id, "us-east-1_") && length(output.client_ids) == 3 && alltrue([for id in values(output.client_ids) : length(id) > 0])
    error_message = "AWS must create the pool and each client, with and without a secret."
  }

  assert {
    condition     = startswith(output.identity_pool_id, "us-east-1:") && length(output.role_arns) == 2
    error_message = "AWS must accept the trust of the roles."
  }

  assert {
    condition     = length(aws_cognito_managed_login_branding.this) == 2 && length(aws_cognito_log_delivery_configuration.this) == 1
    error_message = "AWS must accept the look of the page and the log delivery."
  }
}

run "no_change" {
  command = plan

  variables {
    kms_key_arn       = run.setup_kms.arn
    custom_attributes = { team = { max = 64 }, size = { type = "Number" } }
    apis              = { orders = { scopes = { read = "Read orders" } } }
    domain            = { prefix = "login-sbx-${substr(sha256(run.setup_kms.arn), 0, 12)}" }
    user_pool_logs    = { create = true }

    clients = {
      web    = { callback_urls = ["https://example.com/callback"] }
      server = { secret = true, callback_urls = ["https://example.com/callback"] }
      job    = { type = "machine", secret = true, scopes = ["orders/read"] }
    }

    groups        = { support = { role = {} } }
    identity_pool = { clients = ["web", "server"], principal_tags = { user = "sub" } }
  }

  assert {
    condition     = output.client_ids == run.essentials.client_ids
    error_message = "A second plan must keep each client."
  }
}

run "plus" {
  variables {
    kms_key_arn       = run.setup_kms.arn
    custom_attributes = { team = { max = 64 }, size = { type = "Number" } }
    plan              = "plus"
    threat_protection = { blocked_ip_ranges = ["198.51.100.0/24"] }
    user_pool_logs    = { create = true, types = ["message_errors", "sign_ins"] }
    alarms            = { create = true }
  }

  assert {
    condition     = output.id == run.essentials.id && aws_cognito_user_pool.this.user_pool_tier == "PLUS" && length(output.client_ids) == 0
    error_message = "AWS must change the plan of the same pool."
  }
}

run "back_to_essentials" {
  variables {
    custom_attributes = { team = { max = 64 }, size = { type = "Number" } }
  }

  assert {
    condition     = output.id == run.essentials.id && aws_cognito_user_pool.this.user_pool_tier == "ESSENTIALS"
    error_message = "AWS must take the free plan back in one change."
  }
}
