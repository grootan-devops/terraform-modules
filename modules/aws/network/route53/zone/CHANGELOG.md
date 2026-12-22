# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `network/route53/zone` (plan row 1.6), built to the AWS module standard. There is
no earlier version, so nothing is recreated on upgrade.

### Added

- One public or private hosted zone (`aws_route53_zone`), with VPC associations inline for private
  zones and an optional reusable delegation set for public zones.
- DNSSEC for public zones: 1 or 2 KSKs (`aws_route53_key_signing_key`) keyed by stable names, each
  wrapping a caller `ECC_NIST_P256` / `SIGN_VERIFY` key in us-east-1, and
  `aws_route53_hosted_zone_dnssec`. Off by default.
- Public DNS query logging (`aws_route53_query_log`) to `/aws/route53/<domain_name>` in us-east-1
  through `observability/cloudwatch/log-group`, encrypted with `kms_key_arn`. On by default for
  public zones, off for private zones.
- Accelerated recovery for public zones (`ha.accelerated_recovery`, default `false`).
- DNSSEC alarms `dnssec_internal_failure` and `dnssec_ksk_needing_action` in us-east-1 through
  `observability/cloudwatch/alarm`, created only when `alarms.create` and `dnssec.create` are both
  true.
- `configuration_aliases = [aws.us_east_1]`; the caller passes a us-east-1 provider, checked at
  plan.
- Inline checks of the log key and each signing key, VPC DNS attribute checks, and plan-time
  validation of every input (X1 to X11 in the README).

### Changed (before the first release)

- `tags` limit counts the caller's keys plus the 4 governance tags (union of keys) against 46
  (standard 12). 43 or more caller keys that do not repeat a governance key now fail at plan.
- README states the exact standalone `terraform validate` error (missing `aws.us_east_1`
  provider) and that validation passes through the examples and the composition test.

### Recreation triggers to plan for

- Changing `zone.domain_name` or `zone.type` replaces the zone and changes its name servers.
- Renaming a `dnssec.key_signing_keys` key replaces that KSK (update the parent DS record).
- Changing `logging.create` to false deletes the query log group and its data.
