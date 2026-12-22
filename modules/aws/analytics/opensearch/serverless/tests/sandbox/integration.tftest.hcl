# Sandbox integration tests. They apply real resources and incur OCU charges. Run them only in a
# sandbox account, on a schedule or label:
#
#   terraform test -test-directory=tests/sandbox \
#     -var sandbox_kms_key_arn=... -var sandbox_second_kms_key_arn=... -var sandbox_mrk_kms_key_arn=... \
#     -var sandbox_vpce_id=... -var sandbox_role_arn=... -var sandbox_alarm_topic_arn=...
#
# Preconditions (created outside this module, in the sandbox account and the provider's Region):
# - Three symmetric customer managed keys (one multi-Region, mrk-). The apply role has
#   kms:DescribeKey and kms:CreateGrant on each, scoped to kms:ViaService aoss.<region>.amazonaws.com
#   (README, Caller key policy).
# - An aoss-data interface VPC endpoint (private DNS on) and an existing IAM role in the account.
# - An SNS topic for alarms.
#
# Each scenario keeps its own state (state_key) and is destroyed at the end of the run.
# Manual follow-ups are listed per scenario; record their results in the README open questions.

provider "aws" {}

variable "sandbox_kms_key_arn" {
  description = "Primary test key: symmetric, customer managed, same account and Region."
  type        = string
}

variable "sandbox_second_kms_key_arn" {
  description = "Second symmetric key used to prove that a key change replaces the collection (S8)."
  type        = string
}

variable "sandbox_mrk_kms_key_arn" {
  description = "Multi-Region primary key (mrk-) in the provider's Region (S5)."
  type        = string
}

variable "sandbox_vpce_id" {
  description = "ID of an aoss-data interface VPC endpoint in the sandbox VPC (S2)."
  type        = string
}

variable "sandbox_role_arn" {
  description = "Existing IAM role in the sandbox account used as a data access principal (S4)."
  type        = string
}

variable "sandbox_alarm_topic_arn" {
  description = "SNS topic for the alarm scenario (S7)."
  type        = string
}

variables {
  application = "aosssbx"
  environment = "dev"
  collection = {
    type = "SEARCH"
  }
}

# S1: direct encryption_config with the caller key and no encryption security policy.
# S2: private collection reachable through the aoss-data endpoint.
# Manual: `aws opensearchserverless list-security-policies --type encryption` shows whether AWS
# created an auto-<collection> policy (O2). From an instance in the VPC, sign a request to the
# endpoint output with the role in data_plane_policy_json; from outside the VPC it must fail.
run "s1_s2_direct_encryption_private" {
  state_key = "s1"

  variables {
    name        = "s1"
    kms_key_arn = var.sandbox_kms_key_arn
    network = {
      vpc_endpoint_ids = [var.sandbox_vpce_id]
    }
    reader_arns = {
      sandbox = var.sandbox_role_arn
    }
  }

  assert {
    condition     = aws_opensearchserverless_collection.this.kms_key_arn == var.sandbox_kms_key_arn && output.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "The collection must report the caller key as its kms_key_arn."
  }

  assert {
    condition     = startswith(output.endpoint, "https://") && output.collection_group_name == "aosssbx-dev-s1"
    error_message = "The collection must expose an endpoint and join its owned NextGen group."
  }
}

# S3: public override. Manual: with s1 applied, create an outside network policy that makes
# collection/aosssbx-dev-s1 public, then confirm the endpoint answers from the internet (R3).
# Delete the outside policy afterwards. Terraform cannot detect the overlap (G3).

# S4: data access policy lag and a role that does not exist (O10). A failure of this run means
# AWS validates principals at policy creation; a pass means it accepts unresolved roles.
# Manual: time from apply to the first successful request with sandbox_role_arn (R7).
run "s4_unresolved_role" {
  state_key = "s4"

  variables {
    name        = "s4"
    kms_key_arn = var.sandbox_kms_key_arn
    network = {
      vpc_endpoint_ids = [var.sandbox_vpce_id]
    }
    reader_arns = {
      sandbox = var.sandbox_role_arn
      missing = "arn:${split(":", var.sandbox_role_arn)[1]}:iam::${split(":", var.sandbox_role_arn)[4]}:role/aosssbx-does-not-exist"
    }
  }

  assert {
    condition     = output.access_policy_name == "aosssbx-dev-s4-data"
    error_message = "The data access policy must be created."
  }
}

# S5: multi-Region key (O16).
run "s5_multi_region_key" {
  state_key = "s5"

  variables {
    name        = "s5"
    kms_key_arn = var.sandbox_mrk_kms_key_arn
    network = {
      vpc_endpoint_ids = [var.sandbox_vpce_id]
    }
  }

  assert {
    condition     = aws_opensearchserverless_collection.this.kms_key_arn == var.sandbox_mrk_kms_key_arn
    error_message = "A multi-Region key must encrypt the collection."
  }
}

# S6: vector_options on a NextGen VECTORSEARCH collection (O8).
run "s6_vector_acceleration" {
  state_key = "s6"

  variables {
    name        = "s6"
    kms_key_arn = var.sandbox_kms_key_arn
    collection = {
      type                = "VECTORSEARCH"
      vector_acceleration = "ENABLED"
    }
    network = {
      source_services = ["bedrock.amazonaws.com"]
    }
  }

  assert {
    condition     = aws_opensearchserverless_collection.this.vector_options[0].serverless_vector_acceleration == "ENABLED"
    error_message = "vector_options must be accepted on a NextGen VECTORSEARCH collection."
  }
}

# S7: alarm dimensions and OCU semantics (O18, O23). Manual: after some traffic,
# `aws cloudwatch list-metrics --namespace AWS/AOSS` shows the real ClientId and group dimensions;
# compare them with the alarm dimensions and check that Sum over 60 seconds equals the OCU count.
run "s7_alarms" {
  state_key = "s7"

  variables {
    name        = "s7"
    kms_key_arn = var.sandbox_kms_key_arn
    network = {
      vpc_endpoint_ids = [var.sandbox_vpce_id]
    }
    alarms = {
      create        = true
      sns_topic_arn = var.sandbox_alarm_topic_arn
    }
  }

  assert {
    condition     = length(output.alarm_arns) == 7
    error_message = "Seven alarms must be created."
  }
}

# S8: a key change replaces the collection (R1, O3).
run "s8_first_key" {
  state_key = "s8"

  variables {
    name        = "s8"
    kms_key_arn = var.sandbox_kms_key_arn
    network = {
      vpc_endpoint_ids = [var.sandbox_vpce_id]
    }
  }
}

run "s8_second_key" {
  state_key = "s8"

  variables {
    name        = "s8"
    kms_key_arn = var.sandbox_second_kms_key_arn
    network = {
      vpc_endpoint_ids = [var.sandbox_vpce_id]
    }
  }

  assert {
    condition     = output.id != run.s8_first_key.id && output.kms_key_arn == var.sandbox_second_kms_key_arn
    error_message = "A new key must replace the collection (new collection ID)."
  }
}
