# Sandbox integration test. It creates real, billed resources (a KMS key, a VPC without NAT and a
# two-node Valkey cache) and destroys them at the end. Run it only in a sandbox account:
#
#   TF_VAR_sandbox_account_id='<12-digit account ID of the sandbox account>' \
#   TF_VAR_sandbox_password='<16 to 128 characters, no , " / @>' \
#     terraform test -test-directory=tests/sandbox
#
# The account ID goes into the key policy conditions (aws:SourceAccount and the log group encryption
# context), which must name the account the test runs in.
#
# A plain `terraform test` never runs this file.
#
# What a successful run confirms (spec open questions):
#   O3  the key policy statements KP2 and KP3 (README) are enough for ElastiCache and CloudWatch Logs;
#   O6  ElastiCache accepts transit_encryption_mode = "required" on create;
#   O7  data tiering stays off for t4g;
#   O11 member cluster IDs follow <id>-NNN (asserted below);
#   O13 the /aws/vendedlogs/ log groups and their delivery policy accept log delivery.
# Checked by hand after the run: a TLS client connects to `endpoint` with an IAM token and with the
# password user (O14, self rules), and the final snapshot behaviour (O8; this file turns it off so the
# teardown leaves nothing behind).

variable "sandbox_account_id" {
  type = string
}

variable "sandbox_password" {
  type      = string
  sensitive = true
  ephemeral = true
}

provider "aws" {
  region = "us-east-1"
}

# security/kms declares an aws.replica alias; no replica key is created here.
provider "aws" {
  alias  = "replica"
  region = "us-east-1"
}

variables {
  application = "sandbox"
  environment = "dev"
  name        = "valkey"
}

run "kms" {
  module {
    source = "../../../security/kms"
  }

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    name = "valkey-key"
    service_principals = {
      elasticache = {
        service         = "elasticache.amazonaws.com"
        actions         = ["kms:Decrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey", "kms:CreateGrant"]
        source_accounts = [var.sandbox_account_id]
      }
      logsslow = {
        service            = "logs.us-east-1.amazonaws.com"
        actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        encryption_context = { "aws:logs:arn" = "arn:aws:logs:us-east-1:${var.sandbox_account_id}:log-group:/aws/vendedlogs/elasticache/sandbox-dev-valkey/slow-log" }
      }
      logsengine = {
        service            = "logs.us-east-1.amazonaws.com"
        actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        encryption_context = { "aws:logs:arn" = "arn:aws:logs:us-east-1:${var.sandbox_account_id}:log-group:/aws/vendedlogs/elasticache/sandbox-dev-valkey/engine-log" }
      }
    }
  }
}

run "vpc" {
  module {
    source = "../../../network/vpc"
  }

  variables {
    name        = "valkey-vpc"
    kms_key_arn = run.kms.arn
    cidr_block  = "10.42.0.0/16"
    ha          = { multi_az = true, az_count = 2 }
    subnets = {
      private = { cidrs = ["10.42.0.0/24", "10.42.1.0/24"] }
    }
    nat = { mode = "none" }
  }
}

run "cache" {
  variables {
    kms_key_arn = run.kms.arn
    network = {
      vpc_id            = run.vpc.id
      subnet_ids        = run.vpc.subnet_ids["private"]
      ingress_cidr_ipv4 = { vpc = "10.42.0.0/16" }
    }
    access = {
      users = {
        reader = {}
        legacy = { authentication = "password", password_version = 1 }
      }
    }
    user_passwords = { legacy = var.sandbox_password }
    backup         = { final_snapshot = false }
  }

  assert {
    condition     = output.endpoint != null && output.reader_endpoint != null && output.port == 6379
    error_message = "The cache must expose a primary and a reader endpoint on 6379."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.transit_encryption_mode == "required" && aws_elasticache_replication_group.this.at_rest_encryption_enabled == "true"
    error_message = "AWS must keep in-transit encryption required and at-rest encryption on (O6)."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.kms_key_id == run.kms.arn
    error_message = "The cache must be encrypted with the caller's key."
  }

  assert {
    condition     = contains(aws_elasticache_replication_group.this.member_clusters, "${output.name}-001") && contains(aws_elasticache_replication_group.this.member_clusters, "${output.name}-002")
    error_message = "Member cluster IDs must follow <id>-NNN, which the alarm dimensions assume (O11)."
  }

  assert {
    condition     = length(aws_elasticache_replication_group.this.log_delivery_configuration) == 2
    error_message = "Slow and engine log delivery must be accepted (O13)."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.data_tiering_enabled == false
    error_message = "Data tiering must stay off for t4g (O7)."
  }
}
