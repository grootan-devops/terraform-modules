# Sandbox integration test: creates a real Network Load Balancer. Never runs in CI or in
# the unit gate. Run it only in the sandbox account, from the module directory:
#
#   terraform init -backend=false
#   terraform test -test-directory=tests/sandbox
#
# Put the sandbox resources in tests/sandbox/terraform.tfvars (not committed):
#
#   sandbox = {
#     vpc_id          = "vpc-..."            # VPC with IPv6 for the dualstack run
#     subnet_ids      = ["subnet-...", "subnet-..."] # two AZs, IPv6 CIDRs assigned
#     certificate_arn = "arn:aws:acm:..."    # ACM certificate in the test Region
#     trust_store_arn = "arn:aws:elasticloadbalancing:...:truststore/..."
#     sse_s3_bucket   = "..."                # SSE-S3 bucket with the module's bucket policy statements
#     cmk_bucket      = "..."                # SSE-KMS (customer managed key) bucket with the bucket
#                                            # and key policy statements applied
#   }
#
# Runs share one state, in order. Each run changes the same load balancer, and the
# test destroys everything at the end. Deletion protection is off so teardown works.

variable "sandbox" {
  description = "Existing sandbox resources the test uses (see the header)."
  type = object({
    vpc_id          = string
    subnet_ids      = list(string)
    certificate_arn = string
    trust_store_arn = string
    sse_s3_bucket   = string
    cmk_bucket      = string
  })
}

variables {
  application = "nlbsbx"
  environment = "dev"
  name        = "it"

  load_balancer = {
    deletion_protection = false
  }

  target_groups = {
    app = {
      protocol    = "TCP"
      port        = 8443
      target_type = "ip"
    }
  }
}

# Log delivery to an SSE-S3 bucket (spec section 10, R10).
run "logs_sse_s3_bucket" {
  variables {
    network = {
      vpc_id     = var.sandbox.vpc_id
      subnet_ids = var.sandbox.subnet_ids
    }
    access_logs = {
      bucket = var.sandbox.sse_s3_bucket
      prefix = "nlb-it"
    }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = var.sandbox.certificate_arn
        default_action  = { target_groups = { app = {} } }
      }
    }
  }

  assert {
    condition     = aws_lb.this.access_logs[0].enabled && aws_lb.this.access_logs[0].bucket == var.sandbox.sse_s3_bucket
    error_message = "AWS accepted access logging to the SSE-S3 bucket."
  }
}

# Log delivery to a bucket encrypted with a customer managed key, with the key policy
# statement from access_logs_key_policy_statement_json (seven exact actions) and its
# aws:SourceAccount and aws:SourceArn conditions (spec O4). The AWS Logs sent to Amazon S3
# page documents both conditions; this run confirms NLB log delivery passes them. Keep the S3 Bucket Key off on
# the bucket and name the key by its full ARN in the bucket encryption (same AWS page).
run "logs_cmk_bucket" {
  variables {
    network = {
      vpc_id     = var.sandbox.vpc_id
      subnet_ids = var.sandbox.subnet_ids
    }
    access_logs = {
      bucket = var.sandbox.cmk_bucket
      prefix = "nlb-it"
    }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = var.sandbox.certificate_arn
        default_action  = { target_groups = { app = {} } }
      }
    }
  }

  assert {
    condition     = aws_lb.this.access_logs[0].bucket == var.sandbox.cmk_bucket
    error_message = "AWS accepted access logging to the CMK bucket."
  }
}

# mTLS verify mode with the default policy (spec O10: AWS says verify mode needs a
# non-resumption policy and the default is a Res policy).
run "mtls_with_default_policy" {
  variables {
    network = {
      vpc_id     = var.sandbox.vpc_id
      subnet_ids = var.sandbox.subnet_ids
    }
    access_logs = { enabled = false }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = var.sandbox.certificate_arn
        mutual_authentication = {
          trust_store_arn = var.sandbox.trust_store_arn
        }
        default_action = { target_groups = { app = {} } }
      }
    }
  }

  assert {
    condition     = aws_lb_listener.this["tls"].mutual_authentication[0].mode == "verify" && aws_lb_listener.this["tls"].ssl_policy == "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"
    error_message = "AWS accepted mTLS verify mode with the default policy."
  }
}

# TCP and UDP listeners on the same port (spec O12). UDP needs a target group
# protocol of UDP or TCP_UDP.
run "same_port_tcp_and_udp" {
  variables {
    network = {
      vpc_id     = var.sandbox.vpc_id
      subnet_ids = var.sandbox.subnet_ids
    }
    access_logs = { enabled = false }
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 8443
        target_type = "ip"
      }
      dns = {
        protocol    = "UDP"
        port        = 53
        target_type = "ip"
      }
    }
    listeners = {
      tcp = {
        port           = 53
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
      udp = {
        port           = 53
        protocol       = "UDP"
        default_action = { target_groups = { dns = {} } }
      }
    }
  }

  assert {
    condition     = length(output.listener_arns) == 2
    error_message = "AWS accepted TCP and UDP listeners on the same port."
  }
}

# Target group replacement with create_before_destroy: a port change gives a new name
# hash, so the new group is created before the old one is deleted (spec R1).
run "target_group_replacement" {
  variables {
    network = {
      vpc_id     = var.sandbox.vpc_id
      subnet_ids = var.sandbox.subnet_ids
    }
    access_logs = { enabled = false }
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 9443
        target_type = "ip"
      }
    }
    listeners = {
      tcp = {
        port           = 443
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }

  assert {
    condition     = output.target_group_arns["app"] != run.same_port_tcp_and_udp.target_group_arns["app"]
    error_message = "The port change replaced the target group without a name collision."
  }
}

# Internal dualstack load balancer (spec O7: the provider says internal load balancers
# use ipv4 only; the AWS NLB pages describe internal dualstack).
run "internal_dualstack" {
  variables {
    network = {
      vpc_id          = var.sandbox.vpc_id
      subnet_ids      = var.sandbox.subnet_ids
      ip_address_type = "dualstack"
    }
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port           = 443
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }

  assert {
    condition     = aws_lb.this.internal && aws_lb.this.ip_address_type == "dualstack"
    error_message = "AWS accepted an internal dualstack Network Load Balancer."
  }
}

# Security groups off replaces the load balancer (spec R2, R3).
run "security_group_off" {
  variables {
    network = {
      vpc_id     = var.sandbox.vpc_id
      subnet_ids = var.sandbox.subnet_ids
    }
    security_group = { enabled = false }
    access_logs    = { enabled = false }
    listeners = {
      tcp = {
        port           = 443
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }

  assert {
    condition     = output.arn != run.internal_dualstack.arn && length(output.security_group_ids) == 0
    error_message = "Removing every security group replaced the load balancer."
  }
}

# Turning security groups back on replaces the load balancer again: an NLB created
# without security groups can never gain one.
run "security_group_on_again" {
  variables {
    network = {
      vpc_id     = var.sandbox.vpc_id
      subnet_ids = var.sandbox.subnet_ids
    }
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port           = 443
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }

  assert {
    condition     = output.arn != run.security_group_off.arn && output.security_group_id != null
    error_message = "Adding a security group replaced the load balancer."
  }
}
