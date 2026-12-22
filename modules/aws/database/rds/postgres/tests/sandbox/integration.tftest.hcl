# Sandbox integration test. Creates a real RDS for PostgreSQL instance (charged per hour, plus
# storage, Performance Insights and Enhanced Monitoring) while it exists. Run only in a sandbox
# account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_subnet_ids=["subnet-...","subnet-..."]' \
#     -var 'sandbox_security_group_id=sg-...'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# The key is created beforehand with security/kms in sandbox_region, with KP1 (the role running the
# test as key user and grant user) and KP2 (logs.<region>.amazonaws.com for
# /aws/rds/instance/rdssbx-dev-itest/postgresql and /upgrade) from the module README, and without
# any statement for AWSServiceRoleForRDS. The subnets are private subnets of one VPC in two AZs;
# the security group is a dedicated, non-default group of that VPC.
#
# Deletion protection is off and the final snapshot is skipped here only so the test can destroy
# what it creates. Production keeps the module defaults.
#
# Facts this file checks (open questions of the module design):
#   O1   A symmetric customer managed key is accepted for storage, the managed master secret,
#        Performance Insights and the log groups (run "create").
#   O2   Log delivery and the managed secret work without key access for AWSServiceRoleForRDS:
#        after run "create", log events arrive in /aws/rds/instance/rdssbx-dev-itest/postgresql and
#        the secret is readable by a key user. If not, add KP5 to the key policy and run again.
#   O8   rds.force_ssl = 1 with apply_method immediate shows no perpetual diff: run "replan" plans
#        the same configuration again; check its plan output shows no change to the parameter group.
#   O10  The inline RDSOSMetrics policy is enough for Enhanced Monitoring: after run "create",
#        the RDSOSMetrics log group receives a stream named after the DbiResourceId (output id).
#        If not, fall back to the AWS managed policy AmazonRDSEnhancedMonitoringRole.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "rdssbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn

  network = {
    subnet_ids         = var.sandbox_subnet_ids
    security_group_ids = [var.sandbox_security_group_id]
  }

  ha = {
    multi_az = false
  }

  database = {
    instance_class = "db.t4g.micro"
    engine_version = "17"
  }

  backup = {
    retention_in_days = 1
  }

  logging = {
    retention_in_days = 1
  }

  protection = {
    deletion_protection      = false
    skip_final_snapshot      = true
    delete_automated_backups = true
  }
}

run "create" {
  assert {
    condition     = output.name == "rdssbx-dev-itest" && output.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "The instance is named after the rendered name and encrypted with the sandbox key."
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted && aws_db_instance.this.status == "available"
    error_message = "The instance is available with encrypted storage."
  }

  assert {
    condition     = output.master_user_secret_arn != null && aws_db_instance.this.master_user_secret[0].kms_key_id == var.sandbox_kms_key_arn
    error_message = "RDS manages the master password in a secret encrypted with the sandbox key."
  }

  assert {
    condition     = aws_db_instance.this.performance_insights_kms_key_id == var.sandbox_kms_key_arn
    error_message = "Performance Insights uses the sandbox key."
  }

  assert {
    condition = output.log_group_arns == {
      for type in ["postgresql", "upgrade"] : type => "arn:aws:logs:${var.sandbox_region}:${var.sandbox_account_id}:log-group:/aws/rds/instance/rdssbx-dev-itest/${type}"
    }
    error_message = "The module log groups are the groups RDS exports to."
  }

  assert {
    condition     = output.role_arn != null && aws_db_instance.this.monitoring_role_arn == output.role_arn && aws_db_instance.this.monitoring_interval == 60
    error_message = "Enhanced Monitoring runs with the module role."
  }

  assert {
    condition     = startswith(output.id, "db-") && output.endpoint == "${output.address}:${output.port}"
    error_message = "id is the DbiResourceId and endpoint is address:port."
  }
}

run "replan" {
  command = plan

  assert {
    condition     = contains([for p in aws_db_parameter_group.this.parameter : "${p.name}=${p.value}:${p.apply_method}"], "rds.force_ssl=1:immediate")
    error_message = "rds.force_ssl stays 1 (immediate); compare the plan output for a perpetual diff (O8)."
  }
}

run "monitoring_off" {
  variables {
    monitoring = {
      enhanced_interval = 0
    }
  }

  assert {
    condition     = output.role_arn == null && aws_db_instance.this.monitoring_interval == 0
    error_message = "enhanced_interval = 0 removes the monitoring role."
  }
}
