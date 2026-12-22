# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `security/acm` to the AWS module standard.

### Added

- One Amazon-issued public certificate (`aws_acm_certificate`), DNS validation only, with
  `domain_name`, `subject_alternative_names` and `key_algorithm` (`RSA_2048` default,
  `EC_prime256v1`, `EC_secp384r1`).
- `aws_acm_certificate_validation`, always created: `arn` and `id` are read from it, so consumers
  wait for `ISSUED`. Timeout `validation.timeout` (default `75m`).
- Route 53 validation records in a public hosted zone (`validation.create_dns_records`, default
  `true`; `validation.zone_id`), keyed by input name; a wildcard shares its base name's record.
- Plan-time checks: name format and lengths, at most 100 names, allowed key algorithms, zone ID,
  timeout format, public zone, names inside the zone, and `certificate.require_us_east_1` for
  CloudFront instances mapped to a `us-east-1` provider.
- Optional `days_to_expiry` alarm through `observability/cloudwatch/alarm` (off by default).
- No `kms_key_arn` (ACM uses the AWS managed `aws/acm` key and accepts no customer managed key)
  and no backup vault (AWS Backup does not support ACM); both stated in the README.

### Changed (before the first release)

- `tags` limit counts the caller's keys plus the 4 governance tags (union of keys) against 46
  (standard 12). 43 or more caller keys that do not repeat a governance key now fail at plan.
- `subject_alternative_names` output description now cites where `domain_name` in the set comes
  from (ACM `SubjectAlternativeNames` holds the common name; the provider adds it at plan). Value
  unchanged.

### Recreation

- Changing `certificate.domain_name`, `certificate.subject_alternative_names` or
  `certificate.key_algorithm` replaces the certificate; validation records are added or removed
  only for names that are added or removed. The new
  certificate is created before the old one is deleted. Consumers in another state must move to
  the new `arn` before the old certificate can be deleted (`ResourceInUseException` otherwise).
- Changing `name`, `application` or `environment` renames the alarm, which replaces it.
