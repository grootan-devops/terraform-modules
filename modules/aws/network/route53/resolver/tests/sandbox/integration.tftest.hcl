# Sandbox integration test. Creates real resources (a Resolver endpoint with two ENIs, a rule, query
# logging, alarms) that cost money while they exist. Run only in a sandbox account, never in CI by
# default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_vpc_id=<vpc-...>' \
#     -var 'sandbox_subnet_ids=["<subnet in AZ a>","<subnet in AZ b>"]' \
#     -var 'sandbox_target_ip=<IPv4 of a DNS server reachable from the VPC>' \
#     -var 'sandbox_sns_topic_arn=<topic ARN>' \
#     -var 'sandbox_firehose_arn=<deliverystream ARN in sandbox_region>' \
#     -var 'sandbox_shared_rule_id=<rslvr-rr-... shared with this account through RAM>' \
#     -var 'sandbox_shared_rule_owner=<12-digit account that shared it>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# The key is created beforehand with security/kms in sandbox_region, with statements S1 and S2 from
# the module README for the log group /aws/route53resolver/r53sbx-dev-itest/query-logs.
#
# Facts this file settles, from the spec's open questions:
#   OQ5   Shared rule owner: run "shared_rule" passes only if the data source's owner_id is the
#         account that shared the rule. If it reports this account instead, drop owner_account_id.
#   OQ7   Firehose destination: run "firehose_destination" creates a query log config to Firehose.
#   OQ9   Alarm dimension: after run "outbound_forward_logged", the three outbound alarms leave
#         INSUFFICIENT_DATA within 15 minutes (EndpointId is the right dimension name and case).
#   OQ10  CMK log group: after run "outbound_forward_logged", resolve a name from an instance in the
#         VPC and confirm events arrive in the log group with only S1 in the key policy.
#   OQ11  Log group ARN: the config accepts the log group ARN without :* (asserted below).
#   OQ13  Duplicate domains: manually add a second rule for sandbox.example.internal associated with
#         the same VPC and record AWS's answer in the README; terraform test cannot expect an apply
#         error from the provider.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "r53sbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn

  network  = { vpc_id = var.sandbox_vpc_id, subnet_ids = var.sandbox_subnet_ids }
  outbound = { create = true }

  rules = {
    sandbox = {
      domain_name = "sandbox.example.internal"
      target_ips  = [{ ip = var.sandbox_target_ip }]
      vpc_ids     = { hub = var.sandbox_vpc_id }
    }
  }

  alarms = { create = true, sns_topic_arn = var.sandbox_sns_topic_arn }
}

# Outbound endpoint across two AZs, a FORWARD rule, and query logs to the CMK-encrypted module group.
run "outbound_forward_logged" {
  assert {
    condition     = length(output.endpoint_ip_addresses["outbound"]) == 2 && length(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone])) == 2
    error_message = "The outbound endpoint has one address in each of two AZs."
  }

  assert {
    condition     = output.log_group_arn == "arn:aws:logs:${var.sandbox_region}:${var.sandbox_account_id}:log-group:/aws/route53resolver/r53sbx-dev-itest/query-logs"
    error_message = "The query log group ARN is passed to the config without :* (OQ11)."
  }

  assert {
    condition     = aws_route53_resolver_query_log_config.this[0].destination_arn == output.log_group_arn && output.query_log_config_id != null
    error_message = "The query log config sends to the module log group."
  }

  assert {
    condition     = output.rule_association_ids["sandbox/hub"] != null && output.rule_arns["sandbox"] != null
    error_message = "The FORWARD rule is created and associated with the VPC."
  }

  assert {
    condition     = length(output.alarm_arns) == 3
    error_message = "Three alarms are created for the outbound endpoint (OQ9 is checked in the console)."
  }
}

# OQ7: a Firehose destination is accepted for Resolver query logs.
run "firehose_destination" {
  variables {
    logging = { destination_arn = var.sandbox_firehose_arn }
  }

  assert {
    condition     = aws_route53_resolver_query_log_config.this[0].destination_arn == var.sandbox_firehose_arn && output.log_group_arn == null
    error_message = "The query log config sends to the Firehose stream and no log group is created."
  }
}

# OQ5: a rule shared through RAM is associated, and the owner check holds against AWS.
run "shared_rule" {
  variables {
    shared_rules = {
      corp = {
        rule_id          = var.sandbox_shared_rule_id
        owner_account_id = var.sandbox_shared_rule_owner
        vpc_ids          = { hub = var.sandbox_vpc_id }
      }
    }
  }

  assert {
    condition     = output.rule_association_ids["corp/hub"] != null
    error_message = "The shared rule is associated with the VPC."
  }
}
