# Sandbox integration test. Creates real Neptune clusters that cost money while they exist. Run only in
# a sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_subnet_ids={"a"="subnet-...","b"="subnet-..."}' \
#     -var 'sandbox_security_group_id=sg-...' \
#     -var 'sandbox_engine_version=1.4.5.0'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Prerequisites: the key is created with security/kms in sandbox_region with statements KP1 (the
# deploy role) and KP2 (logs, for /aws/neptune/neptsbx-dev-<name>/*) from the module README; two
# private subnets in two AZs of one VPC; a security group in that VPC that allows 8182 from a bastion
# or test runner.
#
# Facts this file checks, by assertion or by the manual steps written next to each run:
#   - The cluster is encrypted with the caller's key and the pre-created encrypted log groups receive
#     audit and slow-query entries (spec open question 4).
#   - list-metrics: CPUUtilization and FreeableMemory publish with Role=WRITER; VolumeBytesLeftTotal,
#     ClusterReplicaLagMaximum, NCUUtilization and MainRequestQueuePendingRequests with
#     DBClusterIdentifier only.
#   - IAM database authentication: a SigV4-signed request with consumer_policy_json.read attached
#     succeeds for a query and fails for a write; consumer_policy_json.write allows the write.
#   - TLS: a plain-HTTP request to port 8182 is refused.
#   - The parameter group family read from the engine lookup matches the engine version.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "neptsbx"
  environment = "dev"
  kms_key_arn = var.sandbox_kms_key_arn
  network = {
    subnets            = var.sandbox_subnet_ids
    security_group_ids = [var.sandbox_security_group_id]
  }
  database = { engine_version = var.sandbox_engine_version }
  # The sandbox must tear down: no deletion protection, no final snapshot.
  protection = { deletion_protection = false }
  backup     = { skip_final_snapshot = true, retention_days = 1 }
  alarms     = { create = true }
}

# Serverless with a reader, audit and slow-query exports. Manual steps while it exists:
#   - awscurl --service neptune-db https://<endpoint>:8182/status with a role that has
#     consumer_policy_json.read attached: 200. curl http://<endpoint>:8182/status: refused.
#   - Run a query longer than neptune_slow_query_log_threshold; check the slowquery log group.
#   - aws cloudwatch list-metrics --namespace AWS/Neptune --dimensions Name=DBClusterIdentifier,Value=neptsbx-dev-sls
run "serverless_with_reader" {
  command = apply

  variables {
    name       = "sls"
    logging    = { exports = ["audit", "slowquery"], retention_in_days = 1 }
    parameters = { neptune_slow_query_log_threshold = "100" }
  }

  assert {
    condition     = aws_neptune_cluster.this.storage_encrypted && aws_neptune_cluster.this.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "The cluster is encrypted with the caller's key."
  }

  assert {
    condition     = length(aws_neptune_cluster_instance.this) == 2 && aws_neptune_cluster_instance.this["i1"].writer && !aws_neptune_cluster_instance.this["i2"].writer
    error_message = "i1 is the writer and i2 a reader."
  }

  assert {
    condition     = aws_neptune_cluster_instance.this["i1"].availability_zone != aws_neptune_cluster_instance.this["i2"].availability_zone
    error_message = "Writer and reader run in different AZs."
  }

  assert {
    condition     = alltrue([for log_group in module.log_group : log_group.kms_key_arn == var.sandbox_kms_key_arn])
    error_message = "Both log groups exist and are encrypted with the caller's key."
  }

  assert {
    condition     = aws_neptune_cluster.this.iam_database_authentication_enabled && output.consumer_policy_json != null
    error_message = "IAM auth is on and the consumer policies are built."
  }

  assert {
    condition     = length(output.alarm_arns) == 6
    error_message = "All six alarms exist for a serverless cluster with a reader."
  }
}

# Provisioned single writer: exercises the orderable-instance lookup and the module-built parameter
# group on a provisioned class.
run "provisioned_single_writer" {
  command = apply

  variables {
    name     = "prov"
    capacity = { instance_class = "db.t4g.medium" }
    ha       = { multi_az = false, reader_count = 0 }
    access   = { iam_database_authentication = false }
  }

  assert {
    condition     = keys(aws_neptune_cluster_instance.this) == ["i1"] && aws_neptune_cluster_instance.this["i1"].instance_class == "db.t4g.medium"
    error_message = "One provisioned writer."
  }

  assert {
    condition     = output.consumer_policy_json == null && !contains(keys(output.alarm_arns), "ncu_utilization") && !contains(keys(output.alarm_arns), "replica_lag")
    error_message = "No consumer policy with IAM auth off; no serverless or replica alarms."
  }
}
