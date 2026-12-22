# Sandbox integration tests for analytics/kinesis. They create real AWS resources.
# Run only in a sandbox account, from the module root:
#   terraform test -test-directory=tests/sandbox
# The calling shell supplies credentials and the Region (AWS_REGION). A plain `terraform test`
# never reads this directory.
#
# Checks that need resources outside this module, or a human reading CloudTrail, are listed at
# the end of the file as manual steps (S1 window, S7, S9, S10).

provider "aws" {}

provider "aws" {
  alias = "replica"
}

variables {
  application = "kinesis-sbx"
  environment = "dev"
  name        = "events"
}

run "setup_key" {
  module {
    source = "../../security/kms"
  }

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    name                    = "events-key"
    deletion_window_in_days = 7
  }
}

run "setup_rsa_key" {
  # Its own state, so this second security/kms run does not replace the setup_key key.
  state_key = "rsa_key"

  module {
    source = "../../security/kms"
  }

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    name                    = "events-rsa-key"
    key_spec                = "RSA_2048"
    deletion_window_in_days = 7
  }
}

run "setup_role" {
  module {
    source = "../../security/iam/role"
  }

  variables {
    name             = "events-sbx-role"
    trusted_services = ["lambda.amazonaws.com"]
  }
}

# S1: the stream is created with encryption_type KMS and the caller's key. The provider calls
# CreateStream and then StartStreamEncryption, so records written in between are unencrypted
# (manual step M1 below observes the window in CloudTrail).
run "s1_create_encrypted" {
  command = apply

  variables {
    kms_key_arn = run.setup_key.arn
  }

  assert {
    condition     = aws_kinesis_stream.this.encryption_type == "KMS" && aws_kinesis_stream.this.kms_key_id == run.setup_key.arn
    error_message = "The stream must be encrypted with the caller's key."
  }

  assert {
    condition     = aws_kinesis_stream.this.stream_mode_details[0].stream_mode == "ON_DEMAND"
    error_message = "The stream must be on-demand by default."
  }
}

# S2: a key ID resolves to the same ARN, so switching the input form causes no key change (O10).
run "s2_key_id_same_key" {
  command = plan

  variables {
    kms_key_arn = run.setup_key.id
  }

  assert {
    condition     = aws_kinesis_stream.this.kms_key_id == run.setup_key.arn
    error_message = "A key ID must resolve to the key ARN already on the stream."
  }
}

# S3: an asymmetric key is rejected at plan by the inline key check (O6).
run "s3_asymmetric_key_rejected" {
  command = plan

  variables {
    kms_key_arn = run.setup_rsa_key.arn
  }

  expect_failures = [data.aws_kms_key.this]
}

# S5: switch on-demand to provisioned (AWS allows two switches per 24 hours).
run "s5_switch_to_provisioned" {
  command = apply

  variables {
    kms_key_arn = run.setup_key.arn
    capacity    = { mode = "provisioned", shard_count = 1 }
  }

  assert {
    condition     = aws_kinesis_stream.this.stream_mode_details[0].stream_mode == "PROVISIONED" && aws_kinesis_stream.this.shard_count == 1
    error_message = "The stream must switch to provisioned with one shard."
  }
}

# S4: reshard through capacity.shard_count; the provider reads OpenShardCount back.
run "s4_reshard" {
  command = apply

  variables {
    kms_key_arn = run.setup_key.arn
    capacity    = { mode = "provisioned", shard_count = 2 }
  }

  assert {
    condition     = aws_kinesis_stream.this.shard_count == 2
    error_message = "The stream must reshard to two shards."
  }
}

# S6: a same-account role ARN is accepted as a principal in the stream resource policy (O27),
# and a consumer with a role gets its own resource policy.
run "s6_same_account_role_policy" {
  command = apply

  variables {
    kms_key_arn        = run.setup_key.arn
    capacity           = { mode = "provisioned", shard_count = 2 }
    producer_role_arns = { sbx = run.setup_role.arn }
    consumer_role_arns = { sbx = run.setup_role.arn }
    consumers = {
      analytics = { role_arns = { sbx = run.setup_role.arn } }
    }
  }

  assert {
    condition     = length(aws_kinesis_resource_policy.stream) == 1 && length(aws_kinesis_resource_policy.consumer) == 1
    error_message = "The stream and consumer resource policies must be created."
  }

  assert {
    condition     = startswith(output.consumer_arns["analytics"], "${output.arn}/consumer/kinesis-sbx-dev-events-analytics:")
    error_message = "The consumer must be registered on the stream as <stream name>-<key>."
  }
}

# S8: with enforce_consumer_deletion the stream can be destroyed while consumers are registered
# (teardown of this file destroys it).
run "s8_enforce_consumer_deletion" {
  command = apply

  variables {
    kms_key_arn = run.setup_key.arn
    capacity    = { mode = "provisioned", shard_count = 2 }
    stream      = { enforce_consumer_deletion = true }
    consumers   = { analytics = {} }
  }

  assert {
    condition     = aws_kinesis_stream.this.enforce_consumer_deletion
    error_message = "enforce_consumer_deletion must be set."
  }
}

# Manual steps (not automated; record the result in the module README):
# M1 (S1)  CloudTrail: CreateStream precedes StartStreamEncryption for the stream; note the gap.
# M7 (S7)  DynamoDB Kinesis streaming destination into this stream: check which KMS actions the
#          DynamoDB service needs on the stream key (O18).
# M9 (S9)  A KCL 2.x/3.x application whose application name equals a module consumer name
#          (<application>-<environment>-<name>-<key>): check whether KCL reuses or collides
#          with the module-owned consumer (O4).
# M10 (S10) CloudTrail: KMS calls made by the deploying principal during StartStreamEncryption,
#          to list the key actions the deployer needs (O8).
