# Sandbox integration test. It creates real resources: run it only in a sandbox account with
#   terraform test -test-directory=tests/sandbox \
#     -var sandbox_vpc_id=<vpc id> -var 'sandbox_subnet_ids=["<subnet a>","<subnet b>"]' \
#     -var log_bucket_name=<new, globally unique bucket name>
# The VPC and two subnets in different Availability Zones (each /27 or larger) must already exist in
# the same account and Region. The run creates the log bucket itself. A plain `terraform test` never
# reads this directory.
#
# What it checks (spec R10, ALB log delivery with an SSE-S3 bucket):
# 1. policy_statement: the module's access_logs_bucket_policy_statement_json output names the ELB
#    log-delivery principal, s3:PutObject and the access-log and connection-log paths of the bucket.
# 2. log_bucket: a caller-owned bucket with SSE-S3 (AES256) default encryption takes exactly that
#    output as its bucket policy.
# 3. alb_with_logs: the load balancer enables access and connection logs on that bucket. The bucket
#    run comes first, which is what depends_on on the bucket policy does at a call site: AWS
#    rejects the logging attributes with AccessDenied if the policy is not in place.
# 4. access_log_test_file: Elastic Load Balancing wrote ELBAccessLogTestFile under the prefix. It
#    re-applies the log-bucket helper (same state, no change to the bucket) with the read switched on.
#
# Why the bucket is a separate run: in one configuration, a bucket policy built from this module's
# output plus depends_on = [aws_s3_bucket_policy.logs] on the module call is a dependency cycle
# (Terraform 1.16.0 reports Error: Cycle). A caller that applies both in one stack writes the
# statement itself; a caller that uses the output applies the bucket first (README, Usage).
#
# Also checked by hand in the sandbox: one real access-log object arriving after a request to the
# load balancer, and the same bucket with SSE-KMS failing with AccessDenied.

variable "sandbox_vpc_id" {
  description = "Existing VPC in the sandbox account."
  type        = string
}

variable "sandbox_subnet_ids" {
  description = "Two existing subnets of sandbox_vpc_id in different Availability Zones, each /27 or larger."
  type        = list(string)
}

variable "log_bucket_name" {
  description = "Name of the log bucket the test creates; must be globally unique."
  type        = string
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "alb-it"
}

run "policy_statement" {
  command = plan

  variables {
    network = {
      vpc_id     = var.sandbox_vpc_id
      subnet_ids = var.sandbox_subnet_ids
    }
    access_logs     = { bucket = var.log_bucket_name, prefix = "alb" }
    connection_logs = { enabled = true, bucket = var.log_bucket_name, prefix = "conn" }
    load_balancer   = { deletion_protection = false }
  }

  assert {
    condition     = jsondecode(output.access_logs_bucket_policy_statement_json).Version == "2012-10-17" && length(jsondecode(output.access_logs_bucket_policy_statement_json).Statement) == 1
    error_message = "The policy output must be one statement with Version 2012-10-17."
  }

  assert {
    condition     = jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Effect == "Allow" && jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Principal.Service == "logdelivery.elasticloadbalancing.amazonaws.com" && jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Action == "s3:PutObject"
    error_message = "The policy output must allow logdelivery.elasticloadbalancing.amazonaws.com to s3:PutObject."
  }

  assert {
    condition = (
      length(jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Resource) == 2 &&
      can(regex("^arn:aws[a-z-]*:s3:::${var.log_bucket_name}/alb/AWSLogs/[0-9]{12}/\\*$", jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Resource[0])) &&
      can(regex("^arn:aws[a-z-]*:s3:::${var.log_bucket_name}/conn/AWSLogs/[0-9]{12}/\\*$", jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Resource[1]))
    )
    error_message = "The policy output must cover <bucket>/alb/AWSLogs/<account>/* and <bucket>/conn/AWSLogs/<account>/*: ${output.access_logs_bucket_policy_statement_json}."
  }
}

run "log_bucket" {
  command = apply

  module {
    source = "./tests/sandbox/log-bucket"
  }

  variables {
    bucket_name = var.log_bucket_name
    policy_json = run.policy_statement.access_logs_bucket_policy_statement_json
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.logs.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "The log bucket must use SSE-S3 (AES256); ALB logs do not support SSE-KMS."
  }

  assert {
    condition     = jsondecode(aws_s3_bucket_policy.logs.policy).Statement[0].Principal.Service == "logdelivery.elasticloadbalancing.amazonaws.com" && toset(jsondecode(aws_s3_bucket_policy.logs.policy).Statement[0].Resource) == toset(jsondecode(run.policy_statement.access_logs_bucket_policy_statement_json).Statement[0].Resource)
    error_message = "The stored bucket policy must be the module's output statement."
  }
}

run "alb_with_logs" {
  command = apply

  variables {
    network = {
      vpc_id     = var.sandbox_vpc_id
      subnet_ids = var.sandbox_subnet_ids
    }
    access_logs     = { bucket = run.log_bucket.bucket, prefix = "alb" }
    connection_logs = { enabled = true, bucket = run.log_bucket.bucket, prefix = "conn" }
    load_balancer   = { deletion_protection = false }
  }

  assert {
    condition     = aws_lb.this.access_logs[0].enabled == true && aws_lb.this.access_logs[0].bucket == var.log_bucket_name && aws_lb.this.access_logs[0].prefix == "alb"
    error_message = "AWS must accept access logs on the SSE-S3 bucket with the module's policy."
  }

  assert {
    condition     = aws_lb.this.connection_logs[0].enabled == true && aws_lb.this.connection_logs[0].prefix == "conn"
    error_message = "AWS must accept connection logs on the same bucket."
  }

  assert {
    condition     = output.access_logs_bucket_policy_statement_json == run.policy_statement.access_logs_bucket_policy_statement_json
    error_message = "The policy output must not change between plan and apply."
  }
}

run "access_log_test_file" {
  command = apply

  module {
    source = "./tests/sandbox/log-bucket"
  }

  variables {
    bucket_name        = var.log_bucket_name
    policy_json        = run.policy_statement.access_logs_bucket_policy_statement_json
    access_logs_prefix = "alb"
    check_test_file    = true
  }

  assert {
    condition     = endswith(output.test_file_key, "/ELBAccessLogTestFile")
    error_message = "Elastic Load Balancing must write ELBAccessLogTestFile under <prefix>/AWSLogs/<account>/."
  }
}
