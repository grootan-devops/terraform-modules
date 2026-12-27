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

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    name          = "sign-ins"
    encryption    = "aws_key"
    log_delivery  = ["cloudwatch_delivery"]
    force_destroy = true
  }
}

run "setup_stream" {
  state_key = "stream"

  module {
    source = "../../analytics/firehose"
  }

  variables {
    name       = "sign-ins"
    encryption = "aws_key"
    bucket     = { arn = run.setup_bucket.ready.arn }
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
    users         = { first = { email = "first@example.com", groups = ["support"], invitation = false } }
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

  assert {
    condition     = length(aws_cognito_user.this["first"].sub) > 0 && aws_cognito_user.this["first"].status == "FORCE_CHANGE_PASSWORD"
    error_message = "AWS must make a user without an invitation. Got ${aws_cognito_user.this["first"].status}."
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
    users         = { first = { email = "first@example.com", groups = ["support"], invitation = false } }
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

run "setup_service_client" {
  state_key = "service_client"

  module {
    source = "./tests/sandbox/service-client"
  }

  variables {
    user_pool_id = run.plus.id
  }
}

run "sign_ins_to_a_bucket" {
  variables {
    kms_key_arn         = run.setup_kms.arn
    custom_attributes   = { team = { max = 64 }, size = { type = "Number" } }
    plan                = "plus"
    threat_protection   = {}
    user_pool_logs      = { create = true, types = ["message_errors", "sign_ins"], sign_ins_destination = { arn = run.setup_bucket.ready.arn } }
    aws_service_clients = { search = { name_prefix = run.setup_service_client.name_prefix, refresh_token_days = 7 } }
  }

  assert {
    condition     = anytrue([for log in aws_cognito_log_delivery_configuration.this[0].log_configurations : try(log.s3_configuration[0].bucket_arn == run.setup_bucket.arn, false)])
    error_message = "AWS must send the sign-ins to the bucket, next to the errors in CloudWatch."
  }

  assert {
    condition     = aws_cognito_managed_user_pool_client.this["search"].id == run.setup_service_client.id && aws_cognito_managed_user_pool_client.this["search"].refresh_token_validity == 7
    error_message = "The module must take over the client that exists, and change its refresh token."
  }
}

run "bucket_has_no_change" {
  command   = plan
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    name          = "sign-ins"
    encryption    = "aws_key"
    log_delivery  = ["cloudwatch_delivery"]
    force_destroy = true
  }

  assert {
    condition     = output.arn == run.setup_bucket.arn
    error_message = "The bucket must stay. Read in the plan that AWS left its policy alone."
  }
}

run "sign_ins_to_a_stream" {
  variables {
    kms_key_arn       = run.setup_kms.arn
    custom_attributes = { team = { max = 64 }, size = { type = "Number" } }
    plan              = "plus"
    threat_protection = {}
    user_pool_logs    = { create = true, types = ["message_errors", "sign_ins"], sign_ins_destination = { arn = run.setup_stream.arn } }
  }

  assert {
    condition     = output.id == run.plus.id && anytrue([for log in aws_cognito_log_delivery_configuration.this[0].log_configurations : try(log.firehose_configuration[0].stream_arn == run.setup_stream.arn, false)])
    error_message = "AWS must change the receiver of the sign-ins from the bucket to the stream."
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
