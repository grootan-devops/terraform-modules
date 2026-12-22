# AWS Route 53 Hosted Zone Module

Creates one Route 53 hosted zone, public or private. A public zone can add DNSSEC signing with one
or two key-signing keys (KSKs) that wrap the caller's KMS signing keys, DNS query logging to a
KMS-encrypted CloudWatch log group in us-east-1 (on by default), accelerated recovery, and two
DNSSEC CloudWatch alarms. A private zone is associated with the caller's VPCs. The zone is the DNS
authority other modules read through `id` and `name_servers`. Records, delegation and the DS record
in the parent belong to the consumers.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Provider | Created when |
| --- | --- | --- | --- |
| `aws_route53_zone.this` (inline `vpc` blocks for a private zone) | `zone.tf` | default | Always |
| `aws_route53_key_signing_key.this["<ksk name>"]` | `dnssec.tf` | `aws.us_east_1` | One per `dnssec.key_signing_keys` entry (only with `dnssec.create = true`) |
| `aws_route53_hosted_zone_dnssec.this["this"]` | `dnssec.tf` | `aws.us_east_1` | `dnssec.create = true` |
| `module.query_log_group["this"]` (`observability/cloudwatch/log-group`) | `log_group.tf` | `aws.us_east_1` | Query logging on (default for public zones) |
| `aws_route53_query_log.this["this"]` | `query_log.tf` | `aws.us_east_1` | Query logging on |
| `module.alarms["this"]` (`observability/cloudwatch/alarm`), `check.alarm_notifications` | `alarms.tf` | `aws.us_east_1` | `alarms.create = true` **and** `dnssec.create = true` |
| `data.aws_caller_identity.current` | `data.tf` | default | Always (account for the key checks) |
| `data.aws_region.us_east_1` | `data.tf` | `aws.us_east_1` | Always (alias Region check) |
| `data.aws_kms_key.this` | `data.tf` | `aws.us_east_1` | Always (inline check of `kms_key_arn`) |
| `data.aws_kms_key.signing["<ksk name>"]` | `data.tf` | `aws.us_east_1` | One per KSK (inline check of each signing key) |
| `data.aws_vpc.this["<key>"]` | `data.tf` | default | One per `zone.vpc_ids` entry (DNS attribute check) |

There is no top-level `create`. The zone is always created. Optional parts have their own switch:
`dnssec.create` (default `false`), `logging.create` (default `null`: on for public, off for
private), `ha.accelerated_recovery` (default `false`) and `alarms.create` (default `false`).
Optional singletons use `for_each` over `toset(["this"])` (standard 5), so their addresses end in
`["this"]`.

**Providers and Region.** Route 53 is global, but query log groups, DNSSEC signing keys and
Route 53 metrics exist only in us-east-1. The module declares
`configuration_aliases = [aws.us_east_1]` and has no `provider` block or `region` input. The
caller passes both providers:

```hcl
providers = {
  aws           = aws           # the stack's Region; private zone VPCs are associated here
  aws.us_east_1 = aws.us_east_1 # a provider with region = "us-east-1"
}
```

The zone and the VPC reads use the default provider. The key checks, KSKs, DNSSEC, the query log,
the log group and the alarms use `aws.us_east_1`, whose Region is checked at plan (X9). A stack
that already runs in us-east-1 passes the same provider twice.

**Owned and referenced resources.** Owned: everything in the table. Referenced (inputs, never
created): the log key (`kms_key_arn`), the DNSSEC signing keys, the VPCs, the reusable delegation
set, the alarm SNS topic, and the us-east-1 CloudWatch Logs resource policy for
`route53.amazonaws.com`. Out of scope: records (`aws_route53_record`), the DS record in the parent
zone and NS delegation (consumers read `name_servers` and `dnssec_ds_records`), zone associations
made with `aws_route53_zone_association` and cross-account VPC authorisations, delegation sets,
health checks, traffic policies, Resolver (`network/route53/resolver`), Route 53 Profiles,
recovery control and domain registration. The module creates no KMS key, key policy, grant, role or
CloudWatch Logs resource policy, and no account-wide or Region-wide resource.

**Names.** `local.rendered_name = "<application>-<environment>-<name>"`, at most 229 characters,
is the zone's `Name` tag. The zone's DNS name is `zone.domain_name`, because Route 53 names a zone
after its domain (deviation from standard 12, which the service forces). Other names:

| Resource | Name |
| --- | --- |
| Query log group | `/aws/route53/<domain_name>` (fixed by the Route 53 resource policy convention) |
| Log group `Name` tag | `<application>-<environment>-<name>-query-log` |
| KSK | the `dnssec.key_signing_keys` map key, verbatim |
| Alarm | `<application>-<environment>-<name>-<alarm key>` |

**Backup and recovery.** Route 53 is exempt from AWS Backup (it is not on the AWS Backup feature
availability page), so the module creates no vault. Recovery is re-applying the configuration;
records are restored by the stacks that own them. Accelerated recovery
(`ha.accelerated_recovery`, public zones) keeps the public zone's records changeable during a
us-east-1 control plane outage.

**High availability.** Route 53 is a global service with no AZ or Region setting for a zone. The
HA control is `ha.accelerated_recovery` (default `false`, set per stack; standard 3.5). A private
zone is as available as the VPC resolvers it is associated with.

**Failure modes.**

| What fails | Alarm | Operator action |
| --- | --- | --- |
| A KSK's KMS key is disabled, deleted or its policy lacks D1 or D2 | `dnssec_ksk_needing_action` | Fix the key or policy within days, before the DNSKEY signatures expire. Terraform reports no error. |
| Route 53 cannot sign | `dnssec_internal_failure` | Check the DNSSEC status in the console; contact AWS Support if it persists. |
| Query log creation fails with `InsufficientCloudWatchLogsResourcePolicy` | none (apply error) | Add the us-east-1 resource policy below, wait for it to propagate, re-run `terraform apply`. |
| The log key is disabled or deleted | none (the key check fails the next plan) | Re-enable the key; query logs stop arriving while it is disabled. |
| A VPC turns DNS support or hostnames off | none (the VPC check fails the next plan) | Turn both back on; the private zone does not resolve in that VPC meanwhile. |

### Security & Compliance Guardrails

- **Encryption at rest.** The query log group, the module's only resource with encryption at rest,
  is encrypted with `kms_key_arn`. The key is required for every zone, also private zones and
  public zones with logging off (spec OQ1, kept required per standard 3.3). It must be a key ARN
  in us-east-1 (CloudWatch Logs takes no key ID or alias, and the group lives in us-east-1).
  There is no AWS owned or AWS managed key fallback. The module never creates a key, key policy,
  alias or grant. A hosted zone, KSK and query log config have no encryption setting.
- **DNSSEC signing keys are separate inputs** (`dnssec.key_signing_keys[*].signing_key_arn`). A
  signing key signs; it does not encrypt, so it is not `kms_key_arn` (spec OQ2).
- **Inline key checks** (`data.tf`, standard 3.3):
  - Log key (`data.aws_kms_key.this`): enabled; `key_manager = CUSTOMER`; `key_spec` in
    `["SYMMETRIC_DEFAULT"]`; `key_usage = ENCRYPT_DECRYPT`; key in the caller's account; key in
    us-east-1. The `log-group` child repeats the check.
  - Each signing key (`data.aws_kms_key.signing`): enabled; `key_manager = CUSTOMER`; `key_spec`
    in `["ECC_NIST_P256"]`; `key_usage = SIGN_VERIFY`; key in the caller's account; key in
    us-east-1 (Route 53 DNSSEC requirements).
  No data source returns a key policy, so the module cannot verify the statements below.
- **Public exposure is an explicit opt-in.** `zone` has no default: the caller writes
  `type = "public"` or `type = "private"`. A public zone cannot take VPCs; a private zone needs at
  least one.
- **Logging on by default** for public zones (standard 8.3); Route 53 query logging does not cover
  private zones (use Resolver query logging). Query logs hold client subnets and query names; they
  are encrypted and kept 90 days by default.
- **IAM.** The module creates no role and no IAM policy, so `permissions_boundary_arn` does not
  apply. No guardrails (SCP, RCP or deny statements) are added.
- **Secrets.** None. DS and DNSKEY records are public DNS data.
- **Plan-time validation** (standard 8.9). Each rule fails at plan with a message naming the values
  given, and each has an `expect_failures` test:
  - `application`, `name`: non-empty; letters, digits, spaces and `_ . / = + - @` (no `:` or `*`);
    rendered name at most 229 characters. `environment`: `dev`, `staging`, `prod`. `tags`: at most
    46 distinct keys counting the 4 governance tags, no `aws:` keys, AWS tag characters and lengths.
  - `kms_key_arn`: KMS key ARN form; Region us-east-1 (X8).
  - `zone.domain_name`: at least two labels of 1 to 63 characters from `[a-z0-9_-]`, at most 255 in
    total, no trailing dot, no leading `*`. `zone.type` public or private. `comment` at most 256.
    `delegation_set_id` 1 to 32 characters. `vpc_ids` values match `vpc-` plus 8 or 17 hex
    characters, distinct, at most 300. `timeouts` are Go durations.
  - Cross-input rules: X1 private zone with DNSSEC; X2 private zone with `logging.create = true`;
    X3 private zone with accelerated recovery; X4 private zone with a delegation set; X5 private
    zone with no VPCs; X6 public zone with VPCs; X7 1 or 2 KSKs when DNSSEC is on and none when
    off, distinct signing key ARNs, `SIGNING` needs an `ACTIVE` KSK; X8 log and signing keys
    outside us-east-1 (variable and data checks); X9 `aws.us_east_1` not in us-east-1 (data
    postcondition); X10 a VPC with DNS support or DNS hostnames off (data postcondition).
  - KSK names match `^[A-Za-z0-9_]{3,128}$`; KSK status `ACTIVE` or `INACTIVE`; `signing_status`
    `SIGNING` or `NOT_SIGNING`; `logging.retention_in_days` from the CloudWatch Logs list (checked
    again by the child); alarm keys in `disabled` and `thresholds` known, thresholds at least 1,
    `sns_topic_arn` an SNS ARN.
  - X11: `alarms.create = true` with DNSSEC off is allowed and creates nothing.
- **AWS references.** Route 53 security
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/security.html>; DNS best practices
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/best-practices-dns.html>; DNSSEC
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-configuring-dnssec.html>;
  customer managed keys for DNSSEC
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-configuring-dnssec-cmk-requirements.html>;
  enabling signing
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-configuring-dnssec-enable-signing.html>;
  disabling signing
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-configuring-dnssec-disable.html>;
  KSK rotation
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-configuring-dnssec-ksk.html>;
  troubleshooting DNSSEC
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-configuring-dnssec-troubleshoot.html>;
  public DNS query logging
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/query-logs.html>; CloudWatch Logs KMS
  encryption <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html>;
  monitoring with CloudWatch
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/monitoring-hosted-zones-with-cloudwatch.html>;
  accelerated recovery
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/accelerated-recovery.html>; private
  hosted zone considerations
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/hosted-zone-private-considerations.html>;
  domain name format
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DomainNameFormat.html>; quotas
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DNSLimitations.html>;
  CreateKeySigningKey
  <https://docs.aws.amazon.com/Route53/latest/APIReference/API_CreateKeySigningKey.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` (`aws_route53_zone.enable_accelerated_recovery`), with `configuration_aliases = [aws.us_east_1]` |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.17.3 (mock providers; no live AWS
run). The unit and composition tests use `override_during = plan` and so need Terraform 1.11 or
later; the module itself needs 1.9. Child modules: `observability/cloudwatch/log-group` and
`observability/cloudwatch/alarm` (same repository and release), both called with `aws.us_east_1`.

**Known limitation: standalone `terraform validate`.** Run in this folder, `terraform init` succeeds
and `terraform validate` exits 1 with exactly this error (Terraform 1.17.3, no source location):

```text
Error: missing provider provider["registry.terraform.io/hashicorp/aws"].us_east_1
```

A module that declares `configuration_aliases = [aws.us_east_1]` gets no aliased provider when it is
the root, and the module has no `provider` block by design (standard 06). This is expected and the
alias design stays. Validate the module through a root that passes both providers:
`examples/minimal`, `examples/complete` and `tests/compositions/route53-zone` each pass `init` and
`validate` (exit 0), and `terraform test` on `tests/unit.tftest.hcl` passes, because each declares
the `aws.us_east_1` provider.

The provider does not expose the hosted zone features AWS added for tiers, change guardrails,
change history or public DNS fallback, so the module does not either (spec OQ15; recheck each
provider release). `vpc_region` is not exposed: VPCs are associated in the default provider's
Region (spec OQ12).

## Usage Examples

### Minimal Working Example

```hcl
module "zone" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  application = "orders"
  environment = "dev"
  name        = "public-dns"
  kms_key_arn = module.query_log_key.arn

  zone = {
    domain_name = "example.com"
    type        = "public"
  }
}
```

A public zone with query logging on (90 days). The us-east-1 CloudWatch Logs resource policy for
Route 53 must exist first (see below).

### Complete Production Example

```hcl
module "public_zone" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  application = "orders"
  environment = "prod"
  name        = "public-dns"
  kms_key_arn = module.query_log_key.arn
  tags        = { CostCentre = "platform" }

  zone = {
    domain_name = "example.com"
    type        = "public"
    comment     = "Public zone for example.com"
    timeouts    = { create = "4h", update = "4h" }
  }

  dnssec = {
    create = true
    key_signing_keys = {
      ksk_2026 = { signing_key_arn = module.dnssec_key.arn }
    }
  }

  logging = { retention_in_days = 365 }
  ha      = { accelerated_recovery = true }
  alarms  = { create = true, sns_topic_arn = var.alarm_topic_arn }
}

module "private_zone" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  application = "orders"
  environment = "prod"
  name        = "private-dns"
  kms_key_arn = module.query_log_key.arn

  zone = {
    domain_name = "internal.example.com"
    type        = "private"
    vpc_ids     = { core = module.vpc.id }
  }
}
```

Runnable copies, including the two `security/kms` keys with statements K1, D1 and D2, live in
`examples/minimal` and `examples/complete`. Replace `<version>` with the release tag your stack
pins.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name and the `Application` tag. Letters, digits, spaces, `_ . / = + - @`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the rendered name. Same characters as `application`. Rendered name at most 229 characters. Not the DNS name. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN (ARN only, `key/<id>` or `key/mrk-<hex>`) in us-east-1 and the caller's account. Encrypts the query log group. Required for every zone. | `string` | **Required** | Yes |
| `zone` | `domain_name` (required; ForceNew), `type` (required; `public` or `private`; ForceNew), `comment` (null: provider default; at most 256), `force_destroy` (`false`), `vpc_ids` (`{}`; stable key to VPC ID; private zones 1 to 300, public none), `delegation_set_id` (null; public only), `timeouts` (`{}`; `create`, `update`, `delete` as Go durations). | `object({...})` | **Required** | Yes |
| `tags` | Additional tags. At most 46 distinct keys counting the 4 governance tags; no `aws:` keys. Governance tags win. | `map(string)` | `{}` | No |
| `dnssec` | `create` (`false`), `signing_status` (`SIGNING` or `NOT_SIGNING`), `key_signing_keys` (`{}`; KSK name `^[A-Za-z0-9_]{3,128}$` to `{ signing_key_arn, status = "ACTIVE" }`; 1 or 2 when on, none when off; distinct ECC_NIST_P256 SIGN_VERIFY key ARNs in us-east-1). Public zones only. | `object({...})` | `{}` | No |
| `logging` | `create` (`null`: on for public, off for private; `true` on a private zone is rejected), `retention_in_days` (`90`; CloudWatch Logs values or 0). | `object({...})` | `{}` | No |
| `ha` | `accelerated_recovery` (`false`). Public zones only. | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (null; use a us-east-1 topic), `disabled` (set of keys), `thresholds` (key to number, at least 1). Alarms exist only with `dnssec.create = true`. Keys in the Alarms table. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Hosted zone ID. Never null. | No |
| `arn` | Hosted zone ARN. Never null. | No |
| `name` | DNS name of the zone. Never null. | No |
| `kms_key_arn` | The caller's log key, read back by the inline key check. Never null. | No |
| `name_servers` | Name servers of the zone. Never null. | No |
| `query_log_group_arn` | Query log group ARN in us-east-1 (without `:*`); null when logging is off. | No |
| `query_log_group_name` | `/aws/route53/<domain_name>`; null when logging is off. | No |
| `dnssec_signing_status` | `SIGNING` or `NOT_SIGNING`; null when DNSSEC is off. | No |
| `dnssec_ds_records` | KSK name to DS record; `{}` when DNSSEC is off. Public data. | No |
| `dnssec_dnskey_records` | KSK name to DNSKEY record; `{}` when DNSSEC is off. Public data. | No |
| `alarm_arns` | Alarm key to ARN; `{}` unless alarms and DNSSEC are both on. | No |

`name` is the zone's DNS name, because that is the resource's name; the rendered name is only the
`Name` tag. There is no `endpoint`, `role_arn` or `backup_plan_arn` (none exists).

## Caller key policy statements

The module never changes a key policy. Add these when you create the keys with `security/kms` at
the root of your stack. `<account>` is the account ID and `<domain>` is `zone.domain_name`.

**Log key** (`kms_key_arn`, symmetric, us-east-1):

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| K1 | `logs.us-east-1.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn` = `arn:aws:logs:us-east-1:<account>:log-group:/aws/route53/<domain>` (no `:*`) | `service_principals` entry with `encryption_context` |
| K2 | The role that runs Terraform (creates the log group with a key) | `kms:DescribeKey` | AWS adds `kms:ViaService = logs.us-east-1.amazonaws.com` | `key_user_arns`, or the role's IAM policy |
| K3 | Roles that read the query logs | `kms:Decrypt` and the key-user actions CloudWatch Logs needs | `kms:ViaService = logs.us-east-1.amazonaws.com` | `key_user_arns` |

Whether Route 53 itself needs anything on the log key beyond K1 is not documented (spec OQ6; the
sandbox test checks query log creation with K1 only).

**Signing keys** (`dnssec.key_signing_keys[*].signing_key_arn`, `ECC_NIST_P256`, `SIGN_VERIFY`,
us-east-1, one key per KSK):

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| D1 | `dnssec-route53.amazonaws.com` | `kms:DescribeKey`, `kms:GetPublicKey`, `kms:Sign` | `aws:SourceAccount` = `<account>`; `aws:SourceArn` = `arn:aws:route53:::hostedzone/*` (a wildcard, because the key exists before the zone) | `service_principals` entry with `source_accounts` and `source_arns` |
| D2 | `dnssec-route53.amazonaws.com` | `kms:CreateGrant` | `kms:GrantIsForAWSResource = true` | Same entry: add `kms:CreateGrant` to its actions; `security/kms` splits it into its own statement with this condition (and keeps the source conditions on it; spec OQ8, sandbox check) |

Create the signing key with `key_usage = "SIGN_VERIFY"` and `key_spec = "ECC_NIST_P256"`. Without
D1 or D2 the KSK goes to `ACTION_NEEDED` and Terraform reports no error; the
`dnssec_ksk_needing_action` alarm catches it.

**CloudWatch Logs resource policy** (caller-owned, us-east-1, not a key policy). Query log creation
fails with `InsufficientCloudWatchLogsResourcePolicy` until a resource policy like this exists. It
is a Region-wide object (10 per Region), so the module does not create it:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "Route53QueryLogs",
    "Effect": "Allow",
    "Principal": { "Service": "route53.amazonaws.com" },
    "Action": ["logs:CreateLogStream", "logs:PutLogEvents"],
    "Resource": "arn:aws:logs:us-east-1:<account>:log-group:/aws/route53/*",
    "Condition": { "StringEquals": { "aws:SourceAccount": "<account>" } }
  }]
}
```

Create it before the first apply (or add `depends_on` on it in the caller); if the first apply
fails while it propagates, re-run `terraform apply`.

## Alarms

Created in us-east-1 through `observability/cloudwatch/alarm`, only when `alarms.create = true`
**and** `dnssec.create = true`: Route 53 emits DNSSEC metrics only for signed zones, so
`alarms.create = true` with DNSSEC off creates nothing (X11). Namespace `AWS/Route53`, dimension
`HostedZoneId`, statistic `Sum`, period 14400 seconds (AWS emits these metrics about every four
hours), one evaluation period, `GreaterThanOrEqualToThreshold`, missing data `notBreaching`.
`alarms.sns_topic_arn` should be a us-east-1 topic (whether a us-east-1 alarm can notify a topic in
another Region is not verified, spec OQ10). A `check` warns when alarms are on without a topic.

| Key | Metric | Default threshold | Action when it fires |
| --- | --- | --- | --- |
| `dnssec_internal_failure` | `DNSSECInternalFailure` | 1 | Check the zone's DNSSEC status; confirm the signing keys are enabled and allow `dnssec-route53.amazonaws.com`; contact AWS Support if it persists. |
| `dnssec_ksk_needing_action` | `DNSSECKeySigningKeysNeedingAction` | 1 | Fix the KSK's KMS key or its policy (D1, D2) before the DNSKEY signatures expire. |

No alarm is set on the query log group: AWS publishes no threshold guidance for it (spec OQ17).

## Integration

- **Consumes:** `network/vpc` `id` in `zone.vpc_ids` (DNS support and hostnames must be on, which
  is the VPC module's default); `security/kms` `arn` for `kms_key_arn` and each
  `signing_key_arn`; an SNS topic ARN for `alarms.sns_topic_arn`.
- **Produces:** `id` for `security/acm` `validation.zone_id` and for record-owning stacks;
  `name_servers` for the parent zone's NS record or the registrar; `dnssec_ds_records` for the
  parent zone or registrar (publish the DS only after `dnssec_signing_status` is `SIGNING`).
- Do not manage this zone's VPC associations with `aws_route53_zone_association`: the inline set is
  exclusive and the two forms overwrite each other. Cross-account associations are out of scope.

## Known caveats and recreation risks

- **Zone name and type are ForceNew.** Changing `zone.domain_name` or `zone.type` replaces the zone
  and changes its name servers; a public zone cannot become private. Use a reusable delegation set
  (`zone.delegation_set_id`) to keep the same name servers across recreation.
- **KSK names are the map keys.** Renaming a key replaces the KSK and breaks the chain of trust
  until the parent's DS record is updated.
- **Do not change a KSK's `signing_key_arn` in place.** The provider applies nothing and the plan
  shows the same diff forever. Roll keys instead: add a second KSK with the new key, publish its
  DS record, wait for the parent TTL, then remove the old KSK.
- **Disable DNSSEC in AWS's order:** remove the DS record from the parent and wait for its TTL;
  set `signing_status = "NOT_SIGNING"`; set each KSK `status = "INACTIVE"`; then set
  `dnssec.create = false` with no keys. Disabling while a DS record is in the parent breaks
  resolution for validating resolvers.
- Once signing is on, Route 53 caps record TTLs at one week.
- **`zone.force_destroy = true`** deletes every record in the zone on destroy, including records
  created outside Terraform. Default `false`.
- **Inline VPC set is exclusive:** associations made outside this module (other stacks, the console,
  cross-account authorisations) are removed on the next apply.
- **Accelerated recovery** can take hours to enable (raise `zone.timeouts`), and the zone cannot be
  deleted while it is on: set `ha.accelerated_recovery = false` and apply before destroying.
- **Query log group name collisions:** two public zones with the same domain name (for example in a
  migration) both want `/aws/route53/<domain>` in us-east-1; the second fails.
- **First apply** can fail while the CloudWatch Logs resource policy or a new key policy propagates
  (eventual consistency, standard 5); re-run `terraform apply`.
- `zone.comment` null keeps the provider default comment `Managed by Terraform`.

## Cost

A hosted zone is billed per month, plus per million queries. Query logs are billed by CloudWatch
Logs per GB ingested and stored. Each KSK uses a KMS asymmetric key billed per key per month and
per request. Alarms are billed per alarm. Check the Route 53 pricing page for accelerated recovery
before turning it on (not checked in this pass). Defaults: query logging on for public zones
(90 days), everything else off.

## Quotas and limits

Not checked at plan except where noted; see
<https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DNSLimitations.html>.

| Quota | Default |
| --- | --- |
| Hosted zones per account | 500 (adjustable) |
| Records per hosted zone | 10,000 (adjustable) |
| VPCs associated with a private hosted zone | 300 (checked at plan) |
| KSKs per hosted zone | 2 (checked at plan) |
| Query logging configurations per hosted zone | 1 |
| CloudWatch Logs resource policies per Region | 10 (caller-owned) |
| Domain name length | 255 characters, 63 per label (checked at plan) |
