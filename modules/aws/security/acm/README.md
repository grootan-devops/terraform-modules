# AWS ACM Certificate Module

Requests one Amazon-issued public certificate from AWS Certificate Manager (ACM) for a domain name
and optional alternative names (wildcards allowed), validates it by DNS only, and waits until it is
issued. By default it writes the DNS validation CNAMEs into a public Route 53 hosted zone the caller
names; with `validation.create_dns_records = false` the caller writes them from the
`domain_validation_options` output. It exports the issued certificate's ARN for load balancers,
CloudFront and other TLS endpoints, and has one optional alarm on days to expiry.

It does not import certificates, use AWS Private CA, validate by email or HTTP, create a hosted
zone, or manage account-wide or Region-wide ACM settings. It has no `region` input and no provider
block: a certificate for CloudFront comes from a second instance of the module mapped to a
`us-east-1` provider (see [Region and providers](#region-and-providers)).

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Object | File | Created when |
| --- | --- | --- |
| `aws_acm_certificate.this` (`validation_method = "DNS"`, `create_before_destroy`, us-east-1 precondition) | `acm.tf` | Always |
| `aws_acm_certificate_validation.this` (waits for `ISSUED`, timeout `validation.timeout`) | `validation.tf` | Always |
| `aws_route53_record.validation["<name>"]` (CNAME, TTL 60, `allow_overwrite = true`) | `dns.tf` | `validation.create_dns_records = true`; one per input name, a wildcard sharing its base name's record is skipped |
| `data.aws_route53_zone.this["zone"]` (public zone and names-in-zone checks) | `data.tf` | `validation.create_dns_records = true` |
| `data.aws_region.current` (us-east-1 check) | `data.tf` | Always |
| `module.alarms["this"]` (`observability/cloudwatch/alarm`, key `days_to_expiry`) | `alarms.tf` | `alarms.create = true` |
| `check.alarm_notifications` (warning) | `alarms.tf` | Always evaluated |

The optional alarm child uses `for_each` over `toset(["this"])` (standard 5), so its address ends
in `["this"]`.

Owned: the certificate, the validation waiter, the validation records (when created) and the alarm.
Referenced: the public hosted zone (`validation.zone_id`), the SNS topic (`alarms.sns_topic_arn`)
and the Region (the caller's provider). Consumers (`network/alb`, `network/cloudfront`, and others)
take `arn`; the module creates no listener, distribution or association.

`aws_acm_certificate_validation` is not an AWS object. It is the waiter that makes `arn` usable:
`arn` and `id` are read from it, so a consumer that references them is created only after the
certificate is `ISSUED`.

### Security & Compliance Guardrails

- **Private key.** ACM generates the key pair and never releases the private key of an
  Amazon-issued certificate unless the certificate is requested as exportable. The module never
  sets `options`, so certificates are not exportable and Certificate Transparency logging stays on
  (the ACM default).
- **Certificate Transparency.** Every name on a public certificate is published in public
  Certificate Transparency logs, and the module does not opt out. Do not put internal or
  confidential host names on a certificate from this module.
- **Encryption at rest (KMS exemption).** ACM protects private keys with the AWS managed key
  `aws/acm`. Neither `RequestCertificate` nor `aws_acm_certificate` accepts a customer managed key,
  so the module has no `kms_key_arn` input, no inline key check and no `kms_key_arn` output. See
  [KMS exemption](#kms-exemption).
- **Encryption in transit.** The certificate is the TLS credential. The minimum TLS version is set
  by the consumer (the load balancer's or CloudFront's security policy), not here.
- **Validation.** DNS validation only: no email validation, no HTTP validation. The validation
  records must be in public DNS; a private hosted zone fails the plan.
- **Key algorithm.** `RSA_2048` by default; `EC_prime256v1` and `EC_secp384r1` are allowed. Other
  values the provider accepts (`RSA_1024`, `RSA_3072`, `RSA_4096`, `EC_secp521r1`) are rejected at
  plan because ACM does not issue public certificates with them.
- **Identity and access.** The module creates no IAM role or policy, so it has no
  `permissions_boundary_arn` input. The permissions the deploying role needs are listed under
  [Deployer permissions](#deployer-permissions).
- **Backup and recovery (exempt).** AWS Backup does not list ACM as a supported resource type, so
  the module creates no vault. Recovery is re-creation: a new certificate is requested and validated
  in minutes from the same configuration, and ACM renews issued certificates itself (managed
  renewal) while their validation records stay in DNS.
- **High availability.** ACM is a regional service with no Availability Zone setting. Serving
  the same names in several Regions needs one certificate per Region, that is, one module instance
  per Region. The HA controls are managed renewal, which depends on the validation records staying
  in DNS, and the `days_to_expiry` alarm.
- **Logging.** ACM API calls are recorded by CloudTrail in the account. The module owns no log
  group and has no `logging` input.
- Security best practices: <https://docs.aws.amazon.com/acm/latest/userguide/acm-bestpractices.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.17.3 (mock provider; no live AWS
run). The unit tests use run
`state_key` and the composition test uses `override_during`, so the tests need Terraform 1.11 or
later; the module itself needs 1.9. The module declares no `provider` block, no
`configuration_aliases` and no `region` input; the calling stack's provider sets the Region. Child
module: `observability/cloudwatch/alarm` (same repository and release).

## Usage Examples

### Minimal Working Example

```hcl
module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "web"
  certificate = { domain_name = "example.com" }
  validation  = { zone_id = var.zone_id }
}
```

### Complete Production Example

```hcl
# Regional certificate (for example for an ALB); owns the validation records.
module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "web"

  tags = { CostCentre = "platform" }

  certificate = {
    domain_name               = "example.com"
    subject_alternative_names = ["*.example.com", "api.example.com"]
    key_algorithm             = "EC_prime256v1"
  }

  validation = {
    zone_id = var.zone_id
    timeout = "2h"
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { days_to_expiry = 40 }
  }
}

# CloudFront certificate for the same names: a second instance mapped to us-east-1. It writes no
# records; the regional instance owns the same validation CNAMEs.
module "cloudfront_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  providers = {
    aws = aws.us_east_1
  }

  application = "orders"
  environment = "prod"
  name        = "cdn"

  tags = { CostCentre = "platform" }

  certificate = {
    domain_name               = "example.com"
    subject_alternative_names = ["*.example.com"]
    require_us_east_1         = true
  }

  validation = { create_dns_records = false }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn_us_east_1
  }
}
```

Runnable copies, with the provider blocks and variables, live in `examples/minimal` and
`examples/complete`. Replace `<version>` with the release tag your stack pins. Do not add
`depends_on` to the second instance: it would defer the us-east-1 check to apply.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name and the `Application` tag. Letters, digits, `. _ -`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the rendered name. Letters, digits, `. _ -`. Rendered name at most 256 characters. | `string` | **Required** | Yes |
| `certificate` | `domain_name` (required; at most 64 characters), `subject_alternative_names` (`[]`; each at most 253 characters), `key_algorithm` (`"RSA_2048"`, `"EC_prime256v1"` or `"EC_secp384r1"`), `require_us_east_1` (`false`). DNS names: `*` only as the whole leftmost label, labels of letters, digits and inner hyphens up to 63 characters, at least two labels, no trailing period; at most 100 distinct names. Lowercased. Changing any name or `key_algorithm` replaces the certificate. | `object({...})` | **Required** | Yes |
| `validation` | `create_dns_records` (`true`), `zone_id` (`null`; 1 to 32 characters; required when `create_dns_records = true`; a public zone that holds every name), `timeout` (`"75m"`; a duration such as `75m`, `2h`, `1h30m`). | `object({...})` | **Required** | Yes |
| `tags` | Additional tags. At most 46 distinct keys counting the 4 governance tags; keys 1 to 128 characters, not `aws:`; values at most 256. Governance tags win. | `map(string)` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (set of keys), `thresholds` (key to number greater than 0). Keys in the [Alarms](#alarms) table. | `object({...})` | `{}` | No |

Plan-time checks beyond the input validations: `certificate.require_us_east_1 = true` fails unless
the provider's Region is `us-east-1` (precondition on the certificate). When the module writes the
records, the zone must be public and every name (with `*.` removed) must equal the zone name or end
in `.<zone name>` (postconditions on the zone lookup). A zone name with a trailing period or
capitals is matched correctly.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Certificate ARN (same value as `arn`). | No |
| `arn` | ARN of the issued certificate, read from the validation waiter, so known only once the certificate is `ISSUED`. Never null. | No |
| `name` | Rendered name `<application>-<environment>-<name>` (the `Name` tag). | No |
| `domain_name` | The certificate's domain name, lowercased. | No |
| `subject_alternative_names` | Names on the certificate as ACM returns them (`DescribeCertificate` `SubjectAlternativeNames`). ACM puts the common name in this list and the provider adds `domain_name` to the set at plan, so it holds `domain_name` as well as `certificate.subject_alternative_names`. Mock-provider unit tests skip that provider step and see only the names the module sends. | No |
| `domain_validation_options` | Map of certificate name to `{ name, type, value }`, the CNAME to create for that name. A wildcard and its base name have the same record. | No |
| `validation_record_fqdns` | FQDNs of the records this module wrote; `[]` when `validation.create_dns_records = false`. | No |
| `alarm_arns` | Alarm key to ARN; `{}` when alarms are off. | No |

There is no `kms_key_arn` output (KMS exemption), no `endpoint` (a certificate has none), no
`backup_plan_arn` (exempt) and no status or expiry output (those are read before validation
finishes and are stale after the first apply).

## Alarms

Off by default (`alarms.create = false`). Created through `observability/cloudwatch/alarm` with the
module's provider, so the alarm is in the certificate's Region. Alarm names are
`<application>-<environment>-<name>-<key>`.

| Key | Metric | Statistic, period | Condition | Default threshold | Missing data |
| --- | --- | --- | --- | --- | --- |
| `days_to_expiry` | `AWS/CertificateManager` `DaysToExpiry`, dimension `CertificateArn` = `arn` | `Minimum`, 86400 s, 1 period | `LessThanThreshold` | 30 days | `ignore` |

ACM attempts renewal 45 days before expiry for a public certificate (198-day validity at the time
of writing), so the alarm fires when renewal has not completed about two weeks after it started.
When it fires: check the certificate's renewal status in ACM, check that every CNAME in
`domain_validation_options` still resolves in public DNS, and check that the certificate is still
associated with a resource (ACM does not renew a certificate that is not in use).

Not verified (spec open question 10, checked in the sandbox): when the first `DaysToExpiry`
datapoint appears, and whether an SNS topic in another Region works as the alarm action. Use a
topic in the certificate's Region: a `us-east-1` topic for a CloudFront instance. Revisit the
30-day default if certificate validity shrinks further.

## KMS exemption

Standard 03 section 3.3 requires a caller-supplied `kms_key_arn` wherever a module's resources
support encryption at rest with a customer managed key. ACM does not: it encrypts private keys with
the AWS managed key `aws/acm`, and neither the `RequestCertificate` API nor `aws_acm_certificate`
takes a key. The module therefore has no `kms_key_arn` input, no inline key check, no caller key
policy statements and no `kms_key_arn` output. The module does not create, read or change the
`aws/acm` key. Source: ACM data protection
<https://docs.aws.amazon.com/acm/latest/userguide/data-protection.html> and RequestCertificate
<https://docs.aws.amazon.com/acm/latest/APIReference/API_RequestCertificate.html>.

## DNS validation and record ownership

- Record keys are the lowercased input names, so they are known at plan even when the zone ID or
  the certificate is not. A wildcard (`*.example.com`) is not given a record when its base name
  (`example.com`) is also listed, because ACM asks for the same CNAME for both.
- Every name must be known at plan time; names computed during apply are not supported.
- One zone only. Names in several zones: set `create_dns_records = false` and write the records
  from `domain_validation_options` in each zone.
- **External DNS.** With `create_dns_records = false` the module still creates the waiter, so the
  apply waits up to `validation.timeout` for records you create elsewhere. Create them in the same
  apply or before it.
- **One owner per name.** ACM uses the same validation CNAME for a name in every Region of an
  account. When the same names are on certificates in two Regions, exactly one instance writes the
  records and the other sets `create_dns_records = false` (see `tests/compositions/dns-cert`). Two
  writers with `allow_overwrite = true` both think they own the record, and destroying one deletes
  the record the other still needs for renewal.
- **Turning records off.** Changing `create_dns_records` from `true` to `false` deletes the records.
  The certificate stays issued, but ACM can no longer renew it. Create the records elsewhere first.
  The `days_to_expiry` alarm catches a renewal that stalls.

## Region and providers

The module uses the Region of the provider it is given. For CloudFront, which accepts only
certificates in `us-east-1`, call the module a second time with `providers = { aws =
aws.us_east_1 }` and set `certificate.require_us_east_1 = true`. The flag is a plan-time check, not
a Region setting: it fails the plan when the mapping is wrong. The module does not declare
`configuration_aliases`, because a resource's provider cannot be chosen by a variable; one
instance per Region keeps state and blast radius per certificate. The alarm child module inherits
the mapped provider.

## Integration

- `network/alb` and other regional consumers: pass `arn` from an instance in the consumer's
  Region.
- `network/cloudfront`: pass `arn` from a `us-east-1` instance with `require_us_east_1 = true`.
  Every CloudFront alternate domain name must be covered by `domain_name` or a SAN (a wildcard
  covers one label).
- Other consumers (`security/cognito` custom domains, `integration/api-gateway` edge endpoints,
  AppSync) have not been reviewed here; check whether each one needs `us-east-1` and supports the
  chosen `key_algorithm`. `RSA_2048` is the default for that reason.

## Deployer permissions

Derived from the provider calls each object makes; confirm them in the sandbox run.

| Object | Actions |
| --- | --- |
| Certificate | `acm:RequestCertificate`, `acm:DescribeCertificate`, `acm:ListTagsForCertificate`, `acm:AddTagsToCertificate`, `acm:RemoveTagsFromCertificate`, `acm:DeleteCertificate` |
| Validation waiter | `acm:DescribeCertificate` |
| Zone lookup | `route53:GetHostedZone`, `route53:ListResourceRecordSets`, `route53:ListTagsForResource` |
| Validation records | `route53:ChangeResourceRecordSets`, `route53:ListResourceRecordSets`, `route53:GetChange` |
| Alarm | `cloudwatch:PutMetricAlarm`, `cloudwatch:DescribeAlarms`, `cloudwatch:DeleteAlarms`, `cloudwatch:ListTagsForResource`, `cloudwatch:TagResource`, `cloudwatch:UntagResource` |

The Route 53 record actions can be scoped to the zone
(`arn:<partition>:route53:::hostedzone/<zone id>`) and, with the
`route53:ChangeResourceRecordSetsRecordTypes` and `route53:ChangeResourceRecordSetsNormalizedRecordNames`
condition keys, to `CNAME` records whose names start with `_`.

## Known caveats and recreation risks

- **Replacement.** Changing `domain_name`, `subject_alternative_names` or `key_algorithm` replaces
  the certificate (the provider forces a new resource). `create_before_destroy` requests the new
  certificate first, and consumers in the same state switch to it before the old one is deleted.
  A consumer in another state still holds the old ARN, so the delete fails with
  `ResourceInUseException`: apply the consumer's stack with the new `arn` first, then apply this
  one again. Recorded in `CHANGELOG.md`.
- **Validation state.** If the certificate is not `ISSUED` when Terraform reads it (for example it
  failed validation or expired), the waiter drops from state and the next apply waits again, up to
  `validation.timeout`.
- **Timeout.** The default 75 minutes covers normal DNS validation. ACM itself gives up after 72
  hours; a certificate that stays `PENDING_VALIDATION` fails the apply at the timeout and is left in
  the account. Check the records, then apply again.
- **Renewal.** ACM renews only while the validation CNAMEs stay in public DNS and the certificate is
  in use. Do not delete the records by hand.
- **Mock blind spots.** The provider's plan-time logic (`CustomizeDiff`: forced replacement and the
  planned validation options) does not run under the unit tests' mock provider, and the mock cannot
  set the zone's `private_zone` flag. Record keys come from the inputs to stay independent of that
  logic; the composition test plans with an unknown zone ID; the private zone check is covered by
  the sandbox test.

## Cost

Public ACM certificates that are not exportable have no charge. Route 53 charges per hosted zone
and per query (the zone is the caller's), and CloudWatch charges per alarm when alarms are on.

## Quotas and limits

Not checked at plan except where noted; see
<https://docs.aws.amazon.com/acm/latest/userguide/acm-limits.html>.

| Limit | Value |
| --- | --- |
| Domain names per certificate | 10 by default, adjustable to 100 (100 checked at plan) |
| First domain name (common name) | 64 characters (checked at plan) |
| Each name | 253 characters, labels 63 (checked at plan) |
| ACM certificates per Region, and certificates requested per year | Account quotas; see the quota page |
| Tags per certificate | 50 (`tags` plus the 4 governance tags at most 46 distinct keys, checked at plan; the rest is room for `default_tags`) |

## AWS references

- Public certificates and key algorithms:
  <https://docs.aws.amazon.com/acm/latest/userguide/acm-public-certificates.html>
- DNS validation: <https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html>
- Managed renewal: <https://docs.aws.amazon.com/acm/latest/userguide/managed-renewal.html>
- CloudWatch metrics: <https://docs.aws.amazon.com/acm/latest/userguide/cloudwatch-metrics.html>
- Troubleshooting DNS validation:
  <https://docs.aws.amazon.com/acm/latest/userguide/troubleshooting-DNS-validation.html>
- CloudFront certificate requirements:
  <https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cnames-and-https-requirements.html>
- Tag limits: <https://docs.aws.amazon.com/acm/latest/APIReference/API_Tag.html>
- AWS Backup supported resources:
  <https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html>

The page contents were read during discovery; the URLs were not re-fetched in this pass.
