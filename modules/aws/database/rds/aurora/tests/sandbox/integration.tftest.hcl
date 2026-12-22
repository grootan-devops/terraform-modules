# Sandbox integration test. Creates real Aurora clusters that cost money while they exist. Run only in
# a sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_subnet_ids={"a"="subnet-...","b"="subnet-..."}' \
#     -var 'sandbox_security_group_id=sg-...' \
#     -var 'sandbox_global_cluster_identifier=aurorasbx-global' \
#     -var 'sandbox_master_password=<8 to 41 printable characters>' \
#     -var 'sandbox_secondary_region=<another region>' \
#     -var 'sandbox_secondary_kms_key_arn=<key ARN in that region>' \
#     -var 'sandbox_secondary_subnet_ids={"a"="subnet-...","b"="subnet-..."}' \
#     -var 'sandbox_secondary_security_group_id=sg-...'
#
# sandbox_global_cluster_identifier and sandbox_master_password feed run "global_primary" (O9, see the
# steps above it); the password also feeds run "global_secondary" with the sandbox_secondary_*
# values. The password may not contain a slash, a single or double quote, an at sign or a space.
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Prerequisites: the key is created with security/kms in sandbox_region with statements KP1 (the
# deploy role) and KP2 (logs, one per exported type, for /aws/rds/cluster/aurorasbx-dev-<name>/<type>)
# from the module README; two private subnets in two AZs of one VPC; a security group in that VPC
# that allows the engine port from a bastion or test runner.
#
# Facts this file checks (spec open questions), the first two by assertion, the rest by the manual
# steps written next to each run:
#   O9   joining a global cluster that has no writer makes this cluster its primary.
#   O11  list-metrics: CPUUtilization, FreeableMemory and ACUUtilization publish with Role=WRITER;
#        AuroraReplicaLagMaximum and AuroraVolumeBytesLeftTotal with DBClusterIdentifier only.
#   O3   ssl_min_protocol_version on aurora-postgresql: valid values and apply type.
#   O5   managed-secret rotation works with the CMK and no RDS service-linked role key statement.
#   O4   Enhanced Monitoring delivers with an aws:SourceAccount-only trust condition.
#   O8   destroy with Auto Scaling readers present.
#   R11  TLS is enforced: a non-TLS connection is refused (psql sslmode=disable, mysql --ssl-mode=DISABLED).
#   IAM database authentication: connect with an auth token as an access.iam_db_users user.

provider "aws" {
  region = var.sandbox_region
}

# Serves the global secondaries; each secondary resource sets its own region.
provider "aws" {
  alias  = "secondary"
  region = var.sandbox_region
}

variables {
  application = "aurorasbx"
  environment = "dev"
  kms_key_arn = var.sandbox_kms_key_arn
  network = {
    subnets            = var.sandbox_subnet_ids
    security_group_ids = [var.sandbox_security_group_id]
  }
  # The sandbox must tear down: no deletion protection, no final snapshot, no retained backups.
  protection = { deletion_protection = false }
  backup     = { skip_final_snapshot = true, retain_automated_backups = false, retention_days = 1 }
  access     = { iam_db_users = ["sandbox_iam"] }
  alarms     = { create = true }
}

# Serverless v2 PostgreSQL with defaults. Manual steps while it exists:
#   - R11: psql "host=<endpoint> sslmode=disable" fails; sslmode=require succeeds.
#   - IAM auth: CREATE USER sandbox_iam; GRANT rds_iam TO sandbox_iam; then connect with
#     aws rds generate-db-auth-token, using a role that has consumer_policy_json attached.
#   - O5: aws secretsmanager rotate-secret --secret-id <master_user_secret_arn>, then log in with the
#     new password; the secret stays encrypted with kms_key_arn.
#   - O11: aws cloudwatch list-metrics --namespace AWS/RDS --dimensions Name=DBClusterIdentifier,Value=aurorasbx-dev-pg
#   - O4: the instance shows Enhanced Monitoring data in RDSOSMetrics within 5 minutes.
#   - O3: aws rds describe-engine-default-cluster-parameters --db-parameter-group-family aurora-postgresql16
#     and read ssl_min_protocol_version (allowed values, ApplyType).
run "serverless_postgresql" {
  variables {
    name     = "pg"
    database = { engine_version = "16" }
  }

  assert {
    condition     = output.endpoint != null && output.reader_endpoint != null && output.port == 5432
    error_message = "The cluster has writer and reader endpoints on 5432."
  }

  assert {
    condition     = startswith(output.master_user_secret_arn, "arn:aws:secretsmanager:${var.sandbox_region}:${var.sandbox_account_id}:secret:rds!cluster-")
    error_message = "RDS manages the master user secret."
  }

  assert {
    condition     = output.kms_key_arn == var.sandbox_kms_key_arn && length(output.log_group_arns) == 2 && output.role_arn != null
    error_message = "The cluster reads back the key, exports two log types and uses the monitoring role."
  }

  assert {
    condition     = length(output.instance_ids) == 2 && length(output.alarm_arns) == 4
    error_message = "Writer and reader exist; four alarms apply to Serverless v2 PostgreSQL with a reader."
  }
}

# Provisioned Aurora MySQL 3 with TLS 1.3 minimum. Manual steps while it exists:
#   - R11: mysql --ssl-mode=DISABLED fails; --tls-version=TLSv1.2 fails; TLSv1.3 succeeds.
#   - O8: register the reader_autoscaling_target with Application Auto Scaling (min 1, max 2), add a
#     target tracking policy, wait for a scaled-out reader, then let this file destroy the cluster
#     and record whether destroy succeeds or needs the policy removed first.
run "provisioned_mysql" {
  state_key = "mysql"

  variables {
    name     = "my"
    database = { engine = "aurora-mysql", engine_version = "8.0" }
    capacity = { instance_class = "db.r6g.large" }
    access   = { tls_min_version = "TLSv1.3", iam_db_users = ["sandbox_iam"] }
  }

  assert {
    condition     = output.port == 3306 && output.reader_autoscaling_target.resource_id == "cluster:aurorasbx-dev-my"
    error_message = "MySQL listens on 3306 and exports the Auto Scaling target."
  }

  assert {
    condition     = length(output.alarm_arns) == 4 && contains(keys(output.alarm_arns), "volume_bytes_left")
    error_message = "Provisioned MySQL alarms include volume_bytes_left."
  }
}

# O9: global primary. Create the global cluster first, without members, in sandbox_region, with the
# version database.engine_version "16" resolves to (the module checks that they match):
#   aws rds create-global-cluster --global-cluster-identifier aurorasbx-global \
#     --engine aurora-postgresql --engine-version <version> --storage-encrypted
# Then pass -var 'sandbox_global_cluster_identifier=aurorasbx-global'. After apply, describe the
# global cluster: this cluster is the writer member. Remove it from the global cluster and delete
# the global cluster before this file destroys the cluster.
run "global_primary" {
  state_key = "global"

  variables {
    name               = "gl"
    database           = { engine_version = "16" }
    global             = { cluster = "existing", identifier = var.sandbox_global_cluster_identifier }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = var.sandbox_master_password
    capacity           = { instance_class = "db.r6g.large" }
    access             = { iam_db_users = [] }
  }

  assert {
    condition     = output.master_user_secret_arn == null && output.arn != null
    error_message = "The global primary uses a write-only password and has no managed secret."
  }
}

# Global database created by the module with one secondary in sandbox_secondary_region. Facts it
# confirms (sandbox only; the unit tests cannot):
#   G-S1 source_region with a Regional key per secondary is accepted for an encrypted secondary.
#   G-S2 the secondary accepts port, backup, Performance Insights and log export settings.
#   G-S3 destroy removes the secondary from the global cluster, then the global cluster, then the
#        primary, with deletion protection off.
# Manual steps while it exists:
#   - aws rds describe-global-clusters --global-cluster-identifier aurorasbx-dev-gs-global: two
#     members, the sandbox_region cluster is the writer.
#   - aws rds switchover-global-cluster --global-cluster-identifier aurorasbx-dev-gs-global \
#       --target-db-cluster-identifier <secondary cluster ARN>; then run terraform plan on this
#     state and record the diff (expected: none; replication_source_identifier is ignored on
#     the primary and the secondary, and the roles are not in configuration).
#   - Switch back before this file destroys the clusters.
run "global_secondary" {
  state_key = "global_secondary"

  variables {
    name               = "gs"
    database           = { engine_version = "16" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = var.sandbox_master_password
    capacity           = { instance_class = "db.r6g.large" }
    access             = { iam_db_users = [] }
    global = {
      cluster = "create"
      secondaries = [{
        region      = var.sandbox_secondary_region
        kms_key_arn = var.sandbox_secondary_kms_key_arn
        network = {
          subnets            = var.sandbox_secondary_subnet_ids
          security_group_ids = [var.sandbox_secondary_security_group_id]
        }
      }]
    }
  }

  assert {
    condition     = output.global_cluster_id == "aurorasbx-dev-gs-global" && output.global_endpoint != null
    error_message = "The module creates the global cluster and exports its writer endpoint."
  }

  assert {
    condition     = length(output.regional_endpoints) == 2 && output.regional_endpoints[var.sandbox_secondary_region].reader_endpoint != null
    error_message = "regional_endpoints lists the primary and the secondary Region."
  }
}
