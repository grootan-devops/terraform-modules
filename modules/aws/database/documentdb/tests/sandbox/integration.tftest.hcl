# Sandbox integration test. Creates real DocumentDB clusters that cost money while they exist. Run
# only in a sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_vpc_id=vpc-...' \
#     -var 'sandbox_subnet_ids=["subnet-...","subnet-..."]' \
#     -var 'sandbox_client_security_group_id=sg-...' \
#     -var 'sandbox_master_password=<8 to 100 printable characters without / " @ or space>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Prerequisites: the key is created with security/kms in sandbox_region with statements KP1 (the
# deploy role) and KP2 (logs, for /aws/docdb/docdbsbx-dev-<name>/audit and /profiler) from the module
# README; two private subnets in two AZs of sandbox_vpc_id; a client security group in that VPC for a
# bastion or test runner.
#
# Facts this file checks (spec open questions), by assertion or by the manual step next to each run:
#   OQ2  the KMS statements KP1 (kms:ViaService rds.<region>.amazonaws.com) are enough to create the
#        cluster: the apply succeeds with only KP1 and KP2 in the key policy.
#   OQ7  DatabaseConnectionsLimit publishes with DBInstanceIdentifier, so the metric math alarm
#        connections_used_percent leaves INSUFFICIENT_DATA after 15 minutes.
#   R    tls1.2+ refuses a TLS 1.1 client and a non-TLS client.
#   R    the audit log reaches /aws/docdb/<cluster>/audit encrypted with the key.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application     = "docdbsbx"
  environment     = "dev"
  kms_key_arn     = var.sandbox_kms_key_arn
  engine_version  = "5.0.0"
  instance_class  = "db.t4g.medium"
  master_username = "docdbadmin"
  master_password = var.sandbox_master_password
  network = {
    vpc_id                     = var.sandbox_vpc_id
    subnet_ids                 = var.sandbox_subnet_ids
    ingress_security_group_ids = [var.sandbox_client_security_group_id]
  }
  # The sandbox must tear down: no deletion protection and no final snapshot.
  deletion = { protection = false, final_snapshot = false }
  backup   = { retention_days = 1 }
  logging  = { exports = ["audit", "profiler"], audit_events = "all", retention_in_days = 1 }
  alarms   = { create = true }
}

# Two instances on 5.0. Manual steps while it exists:
#   - TLS: mongosh "mongodb://<endpoint>:27017/?tls=false" fails; with --tls and global-bundle.pem it
#     succeeds.
#   - Audit: run a createCollection, then find the event in /aws/docdb/docdbsbx-dev-v5/audit;
#     aws logs describe-log-groups shows kmsKeyId = sandbox_kms_key_arn.
#   - OQ7: aws cloudwatch list-metrics --namespace AWS/DocDB --metric-name DatabaseConnectionsLimit
#     lists DBInstanceIdentifier = docdbsbx-dev-v5-1, and the alarm docdbsbx-dev-v5-connections_used_percent_1
#     is OK after 15 minutes.
run "engine_5" {
  variables {
    name = "v5"
    ha   = { instance_count = 2 }
  }

  assert {
    condition     = output.id == "docdbsbx-dev-v5" && output.port == 27017 && output.endpoint != null && output.reader_endpoint != null
    error_message = "The cluster has endpoints on 27017."
  }

  assert {
    condition     = output.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "The cluster is encrypted with the caller's key."
  }

  assert {
    condition     = length(output.instance_arns) == 2 && alltrue([for arn in values(output.instance_arns) : startswith(arn, "arn:aws:rds:${var.sandbox_region}:${var.sandbox_account_id}:db:docdbsbx-dev-v5-")])
    error_message = "Two instances exist."
  }

  assert {
    condition     = toset(keys(output.log_group_arns)) == toset(["audit", "profiler"])
    error_message = "Both log groups exist."
  }

  assert {
    condition     = contains(keys(output.alarm_arns), "replica_lag") && contains(keys(output.alarm_arns), "connections_used_percent_2")
    error_message = "Instance and cluster alarms exist."
  }
}

# One instance on 8.0 with tls1.3+. Manual step: a TLS 1.2-only client is refused.
run "engine_8" {
  variables {
    name           = "v8"
    engine_version = "8.0.0"
    tls            = "tls1.3+"
    ha             = { instance_count = 1 }
    logging        = { exports = [], audit_events = "none", retention_in_days = 1 }
  }

  assert {
    condition     = output.id == "docdbsbx-dev-v8" && length(output.instance_arns) == 1 && output.log_group_arns == {}
    error_message = "A single-instance 8.0 cluster exports no logs."
  }

  assert {
    condition     = !contains(keys(output.alarm_arns), "replica_lag")
    error_message = "A single instance has no replica_lag alarm."
  }
}
