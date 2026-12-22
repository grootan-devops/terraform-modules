# Sandbox integration test. Creates real hosted zones, KSKs, a query log group and alarms that cost
# money while they exist (accelerated recovery can take hours to turn on). Run only in a sandbox
# account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<stack Region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_domain=<a test domain, for example r53sbx.example.net>' \
#     -var 'sandbox_kms_key_arn=<us-east-1 symmetric key ARN>' \
#     -var 'sandbox_signing_key_arn_a=<us-east-1 ECC_NIST_P256 key ARN>' \
#     -var 'sandbox_signing_key_arn_b=<second us-east-1 ECC_NIST_P256 key ARN>' \
#     -var 'sandbox_vpc_id=<VPC in sandbox_region with DNS support and hostnames on>' \
#     -var 'sandbox_alarm_topic_arn=<SNS topic ARN in us-east-1>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Prerequisites, created beforehand outside this module:
#   - A CloudWatch Logs resource policy in us-east-1 that lets route53.amazonaws.com call
#     logs:CreateLogStream and logs:PutLogEvents on
#     arn:aws:logs:us-east-1:<account>:log-group:/aws/route53/*, scoped by aws:SourceAccount.
#   - The log key with statement K1 for /aws/route53/<sandbox_domain> (module README).
#   - Two signing keys with statements D1 and D2, created with security/kms (which also puts
#     aws:SourceAccount and aws:SourceArn on the CreateGrant statement).
#
# Facts this file checks, from the spec's open questions:
#   OQ5   KSK, DNSSEC and query log calls work through the aws.us_east_1 alias while the zone uses
#         the default provider in another Region ("alias_default", "dnssec_enable").
#   OQ6   Query log creation succeeds with only K1 on the log key ("alias_default").
#   OQ8   The KSK reaches ACTIVE and signing starts with D2 as security/kms writes it
#         ("dnssec_enable"); if the KSK goes to ACTION_NEEDED, D2 needs a different condition.
#   OQ9   Changing a KSK's signing key ARN in place is a no-op in AWS: the DS record stays the old
#         key's ("ksk_arn_change_in_place").
#   OQ11  Accelerated recovery timing; the zone timeouts are raised for it.
#   Risk 4 The AWS DNSSEC disable order: NOT_SIGNING, then INACTIVE keys, then DNSSEC off.

variable "sandbox_region" {
  description = "Region of the default provider (the stack's Region; the private zone's VPC is here)."
  type        = string
}

variable "sandbox_account_id" {
  description = "Sandbox account ID."
  type        = string
}

variable "sandbox_domain" {
  description = "Test domain for the public zone; it does not need to be delegated."
  type        = string
}

variable "sandbox_kms_key_arn" {
  description = "us-east-1 symmetric key ARN with statement K1 for /aws/route53/<sandbox_domain>."
  type        = string
}

variable "sandbox_signing_key_arn_a" {
  description = "First us-east-1 ECC_NIST_P256 SIGN_VERIFY key ARN with statements D1 and D2."
  type        = string
}

variable "sandbox_signing_key_arn_b" {
  description = "Second us-east-1 ECC_NIST_P256 SIGN_VERIFY key ARN with statements D1 and D2."
  type        = string
}

variable "sandbox_vpc_id" {
  description = "VPC in sandbox_region with DNS support and DNS hostnames on."
  type        = string
}

variable "sandbox_alarm_topic_arn" {
  description = "SNS topic in us-east-1 for the DNSSEC alarms."
  type        = string
}

provider "aws" {
  region = var.sandbox_region
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

variables {
  application = "r53sbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn
  zone = {
    domain_name = var.sandbox_domain
    type        = "public"
    timeouts    = { create = "6h", update = "6h", delete = "1h" }
  }
}

# Public zone with the default query logging, through the alias.
run "alias_default" {
  assert {
    condition     = output.query_log_group_name == "/aws/route53/${var.sandbox_domain}" && output.query_log_group_arn == "arn:aws:logs:us-east-1:${var.sandbox_account_id}:log-group:/aws/route53/${var.sandbox_domain}"
    error_message = "The query log group is created in us-east-1 in the sandbox account."
  }

  assert {
    condition     = length(aws_route53_query_log.this) == 1 && length(output.name_servers) == 4
    error_message = "The query log config exists and the zone has four name servers."
  }

  assert {
    condition     = output.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "The log key is read back through the alias."
  }
}

# DNSSEC with one KSK and the alarms, notifying a us-east-1 topic (OQ10).
run "dnssec_enable" {
  variables {
    dnssec = {
      create           = true
      key_signing_keys = { ksk_a = { signing_key_arn = var.sandbox_signing_key_arn_a } }
    }
    alarms = { create = true, sns_topic_arn = var.sandbox_alarm_topic_arn }
  }

  assert {
    condition     = output.dnssec_signing_status == "SIGNING" && length(output.dnssec_ds_records["ksk_a"]) > 0
    error_message = "Signing starts and the KSK has a DS record (D1 and D2 are sufficient)."
  }

  assert {
    condition     = length(output.alarm_arns) == 2 && alltrue([for arn in values(output.alarm_arns) : startswith(arn, "arn:aws:cloudwatch:us-east-1:")])
    error_message = "Both DNSSEC alarms are created in us-east-1."
  }
}

# Rollover step 1: add a second KSK.
run "ksk_rollover_add" {
  variables {
    dnssec = {
      create = true
      key_signing_keys = {
        ksk_a = { signing_key_arn = var.sandbox_signing_key_arn_a }
        ksk_b = { signing_key_arn = var.sandbox_signing_key_arn_b }
      }
    }
  }

  assert {
    condition     = length(output.dnssec_ds_records) == 2
    error_message = "Two KSKs, each with a DS record."
  }
}

# Rollover step 2: remove the old KSK (it is deactivated and deleted by the provider).
run "ksk_rollover_remove_old" {
  variables {
    dnssec = {
      create           = true
      key_signing_keys = { ksk_b = { signing_key_arn = var.sandbox_signing_key_arn_b } }
    }
  }

  assert {
    condition     = keys(output.dnssec_ds_records) == ["ksk_b"] && output.dnssec_signing_status == "SIGNING"
    error_message = "Signing continues on the new KSK alone."
  }
}

# OQ9: pointing ksk_b at key A in place. Expected: the apply reports success, AWS keeps key B, so
# the DS record is unchanged and the next plan shows the same diff again.
run "ksk_arn_change_in_place" {
  variables {
    dnssec = {
      create           = true
      key_signing_keys = { ksk_b = { signing_key_arn = var.sandbox_signing_key_arn_a } }
    }
  }

  assert {
    condition     = output.dnssec_ds_records["ksk_b"] == run.ksk_rollover_remove_old.dnssec_ds_records["ksk_b"]
    error_message = "The in-place ARN change did not take effect in AWS (the DS record is still key B's)."
  }
}

run "ksk_arn_restore" {
  variables {
    dnssec = {
      create           = true
      key_signing_keys = { ksk_b = { signing_key_arn = var.sandbox_signing_key_arn_b } }
    }
  }
}

# Disable order step 1: stop signing, keys stay active.
run "disable_not_signing" {
  variables {
    dnssec = {
      create           = true
      signing_status   = "NOT_SIGNING"
      key_signing_keys = { ksk_b = { signing_key_arn = var.sandbox_signing_key_arn_b } }
    }
  }

  assert {
    condition     = output.dnssec_signing_status == "NOT_SIGNING"
    error_message = "Signing is off."
  }
}

# Disable order step 2: deactivate the keys.
run "disable_keys_inactive" {
  variables {
    dnssec = {
      create           = true
      signing_status   = "NOT_SIGNING"
      key_signing_keys = { ksk_b = { signing_key_arn = var.sandbox_signing_key_arn_b, status = "INACTIVE" } }
    }
  }

  assert {
    condition     = aws_route53_key_signing_key.this["ksk_b"].status == "INACTIVE"
    error_message = "The KSK is inactive."
  }
}

# Disable order step 3: remove DNSSEC and the KSKs; the alarms go with them.
run "disable_dnssec_off" {
  assert {
    condition     = output.dnssec_signing_status == null && output.dnssec_ds_records == {} && output.alarm_arns == {}
    error_message = "DNSSEC, the KSKs and the alarms are removed."
  }
}

# OQ11: accelerated recovery on (can take hours), then off again so the zone can be destroyed.
run "accelerated_recovery_on" {
  variables {
    ha = { accelerated_recovery = true }
  }

  assert {
    condition     = aws_route53_zone.this.enable_accelerated_recovery == true
    error_message = "Accelerated recovery is on."
  }
}

run "accelerated_recovery_off" {
  variables {
    ha = { accelerated_recovery = false }
  }

  assert {
    condition     = aws_route53_zone.this.enable_accelerated_recovery == false
    error_message = "Accelerated recovery is off, so the zone can be deleted."
  }
}

# A private zone in its own state: VPC association with the DNS attribute checks, no query log.
run "private_zone" {
  state_key = "private"

  variables {
    name = "itest-private"
    zone = {
      domain_name = "internal.${var.sandbox_domain}"
      type        = "private"
      vpc_ids     = { sandbox = var.sandbox_vpc_id }
    }
  }

  assert {
    condition     = length(aws_route53_zone.this.vpc) == 1 && output.query_log_group_arn == null
    error_message = "The private zone is associated with the VPC and has no query log."
  }
}
