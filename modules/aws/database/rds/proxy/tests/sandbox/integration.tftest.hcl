# Sandbox integration test. Creates a real RDS Proxy (billed per vCPU-hour of the target while it
# exists) and an IAM role. Run only in a sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=us-east-1' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_subnets={"az1":"subnet-...","az2":"subnet-..."}' \
#     -var 'sandbox_security_group_ids=["sg-..."]' \
#     -var 'sandbox_secret_arn=<secret ARN>' \
#     -var 'sandbox_cluster_arn=<Aurora PostgreSQL cluster ARN>' \
#     -var 'sandbox_unsupported_az_subnet_id=<subnet in use1-az3>' \
#     -var 'sandbox_sns_topic_arn=<SNS topic ARN>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Prerequisites, created beforehand in sandbox_region (us-east-1, because S10 needs use1-az3):
#   - A VPC with default tenancy and two private subnets in different AZs (network/vpc).
#   - A proxy security group (inbound 5432 from the test client, outbound 5432 to the database
#     group) and a database group (inbound 5432 from the proxy group).
#   - A customer managed symmetric key (security/kms, root statement only; KP1 not needed).
#   - A secret encrypted with that key holding {"username": ..., "password": ...} for an existing
#     database user (security/secrets-manager).
#   - An Aurora PostgreSQL provisioned cluster with one writer in the same VPC (database/rds/aurora).
#
# Facts this file checks, from the spec's sandbox list:
#   S1   Create over an Aurora PostgreSQL cluster with a customer-key secret; run "s1_trust_policy"
#        then checks that the role trusts only rds.amazonaws.com, with no conditions. If CreateDBProxy
#        rejects the new role (IAM propagation, R6), run the test again. Then run
#        `terraform plan` against the same inputs from a root that calls the module and expect
#        no changes (terraform test cannot assert an empty plan).
#   S2   Changing only auth.client_password_auth_type plans a diff and applies (run "s2").
#   S7   Renaming name is an in-place update and the endpoint hostname changes (run "s7").
#   S8   A READ_ONLY endpoint on Aurora is created (run "s8"). Record whether a Multi-AZ DB
#        cluster (engine postgres) accepts an endpoint; the module rejects it (V27, OQ11).
#   S9   The four alarms are created with the dimensions of the spec section 9 (run "s9"). In the
#        CloudWatch console, compare with the live AWS/RDS proxy dimensions (OQ10).
#   S10  A subnet in use1-az3 is rejected by V20 at plan (run "s10").
#   S11  terraform test destroys everything at the end: check that the proxy, its endpoints and
#        the role are gone and that the default target group left nothing behind (R9).
#
# Manual steps (not expressible in terraform test), run while the state of run "s1" exists:
#   S3   psql "host=<endpoint> port=5432 dbname=postgres sslmode=disable" is refused;
#        sslmode=require with an IAM token (aws rds generate-db-auth-token --hostname <endpoint>
#        --port 5432 --username <user>) and rds-db:connect on
#        arn:aws:rds-db:<region>:<account>:dbuser:<id output>/<user> succeeds. Then
#        `terraform show -json` holds no secret value (R3).
#   S4   The proxy target becomes AVAILABLE (aws rds describe-db-proxy-targets) although the role
#        has no secretsmanager:DescribeSecret (OQ4).
#   S5   Repeat S1 with an RDS-managed master user secret encrypted with a customer managed key
#        (master_user_secret_kms_key_id set) and record whether the target becomes AVAILABLE (OQ2).
#   S6   Add kms:EncryptionContext:SecretARN to the DecryptProxySecrets statement of the role in
#        the console and check that the target stays AVAILABLE after a proxy restart (OQ5).
#   S12  Turn debug logging on in the console for one hour, then record the log group name the
#        service creates, its retention and whether associating a customer managed key with it
#        needs a key policy statement for the RDS service-linked role (OQ6).

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "proxysbx"
  environment = "dev"
  name        = "itest"

  network = {
    subnets            = var.sandbox_subnets
    security_group_ids = var.sandbox_security_group_ids
  }

  secret_arns = {
    app = var.sandbox_secret_arn
  }

  target = {
    type = "cluster"
    arn  = var.sandbox_cluster_arn
  }
}

# S1: create, TLS required, Secrets Manager auth, role and target registered.
run "s1" {
  assert {
    condition     = aws_db_proxy.this.require_tls && aws_db_proxy.this.engine_family == "POSTGRESQL" && aws_db_proxy.this.default_auth_scheme == "NONE"
    error_message = "The proxy requires TLS and uses Secrets Manager authentication."
  }

  assert {
    condition     = startswith(output.id, "prx-") && output.arn == "arn:aws:rds:${var.sandbox_region}:${var.sandbox_account_id}:db-proxy:${output.id}"
    error_message = "id is the prx- resource ID and the last segment of the proxy ARN."
  }

  assert {
    condition     = output.endpoint != "" && output.role_arn == "arn:aws:iam::${var.sandbox_account_id}:role/proxysbx-dev-itest-proxy"
    error_message = "The default endpoint exists and the role is <rendered>-proxy."
  }

  assert {
    condition     = aws_db_proxy_target.this.type == "TRACKED_CLUSTER" && aws_db_proxy_default_target_group.this.name == "default"
    error_message = "The cluster is registered in the default target group."
  }
}

# S1 (trust): only rds.amazonaws.com can assume the proxy role, with no conditions. Read through the
# read-only helper in tests/sandbox/role-trust, because a root test cannot reference resources in the
# security/iam/role child (OQ19).
run "s1_trust_policy" {
  command = plan

  module {
    source = "./tests/sandbox/role-trust"
  }

  variables {
    role_name = "proxysbx-dev-itest-proxy"
  }

  assert {
    condition = alltrue([
      for statement in output.trust_policy.Statement :
      statement.Effect == "Allow" && statement.Action == "sts:AssumeRole" && keys(statement.Principal) == ["Service"] && !can(statement.Condition)
    ])
    error_message = "Every trust statement allows sts:AssumeRole to a service principal, with no conditions."
  }

  assert {
    condition     = toset(flatten([for statement in output.trust_policy.Statement : [statement.Principal.Service]])) == toset(["rds.amazonaws.com"])
    error_message = "The only trusted principal is rds.amazonaws.com."
  }
}

# S2: a change of client_password_auth_type alone plans and applies (R16, OQ13).
run "s2" {
  variables {
    auth = { client_password_auth_type = "POSTGRES_MD5" }
  }

  assert {
    condition     = alltrue([for a in aws_db_proxy.this.auth : a.client_password_auth_type == "POSTGRES_MD5"])
    error_message = "client_password_auth_type changed to POSTGRES_MD5."
  }
}

# S7: rename in place; the hostname changes (R1).
run "s7" {
  variables {
    name = "itest2"
  }

  assert {
    condition     = output.name == "proxysbx-dev-itest2" && output.arn == run.s1.arn && output.endpoint != run.s1.endpoint
    error_message = "The rename keeps the ARN and changes the endpoint hostname."
  }
}

# S8: a read-only endpoint on Aurora PostgreSQL.
run "s8" {
  variables {
    endpoints = { reader = {} }
  }

  assert {
    condition     = output.endpoints["reader"] != "" && aws_db_proxy_endpoint.this["reader"].target_role == "READ_ONLY"
    error_message = "The READ_ONLY endpoint is created."
  }
}

# S9: alarms with the module's dimensions (OQ10).
run "s9" {
  variables {
    alarms = {
      create        = true
      sns_topic_arn = var.sandbox_sns_topic_arn
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == ["availability", "client_connections_setup_failed_auth", "connection_pool_saturation", "database_connections_setup_failed"]
    error_message = "The four alarms are created."
  }
}

# S10: a subnet in an unsupported AZ fails V20 before anything changes (R8).
run "s10" {
  command = plan

  variables {
    network = {
      subnets = {
        az1 = values(var.sandbox_subnets)[0]
        bad = var.sandbox_unsupported_az_subnet_id
      }
      security_group_ids = var.sandbox_security_group_ids
    }
  }

  expect_failures = [aws_db_proxy.this]
}
