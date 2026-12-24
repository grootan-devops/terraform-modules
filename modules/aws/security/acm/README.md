# AWS ACM Certificate Module

One TLS certificate for one or more domains. The module proves in Route 53 that the domains are yours, and waits until AWS has issued the certificate. AWS renews it by itself.

You only need `domain_name` and `zone_id`. The certificate is free.

### Architecture & Managed Resources

```mermaid
flowchart LR
  zone[network/route53/zone] -->|zone_id| record["aws_route53_record.validation[name]"]
  names[domain_name, other_names] --> cert["aws_acm_certificate.this"]
  cert --> record
  record --> valid["aws_acm_certificate_validation.this"]
  valid -->|arn| use[network/load-balancer, network/cloudfront, integration/api-gateway]
  cert -->|validation_records| other[Another DNS service]
  cert --> alarm["module.alarms"]
  cert --> alert["aws_cloudwatch_event_rule.alert[label]"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_acm_certificate.this` | Once | `domain_name`, `other_names`, `key_algorithm`, `exportable`, `private_ca` |
| `aws_route53_record.validation["<name>"]` | One per name. A wildcard shares the record of its domain | `validation = "dns"` |
| `aws_acm_certificate_validation.this` | On | `wait_minutes` |
| Alarm, by [`alarm`](../../observability/cloudwatch/alarm/README.md) | Off | `alarms` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| A certificate for a domain in Route 53 | `domain_name`, `zone_id` |
| Several names | `other_names`, and `other_zone_ids` for names in another zone |
| All names one level below | `other_names = ["*.example.com"]`. It does not cover `example.com` itself |
| A domain at another DNS service | `validation = "dns_elsewhere"`, see below |
| **CloudFront** | A second call with a provider in **us-east-1** |
| A server outside AWS | `exportable = true`, **paid** |
| Names that exist only inside your networks | `private_ca`. The authority itself has a high fixed price |

#### A domain at another DNS service

1. Apply with `validation = "dns_elsewhere"` and `wait_minutes = 0`.
2. Make the records of `validation_records` at your DNS service. **Leave them there for ever:** AWS needs them for each renewal.
3. Remove `wait_minutes` and apply again. Now the module waits until the certificate is issued.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }`. The zone must be in the same account, or use `dns_elsewhere` |
| Use it from another account | Not supported by AWS: make one there |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS. Call the module once for each Region: the validation record is the same |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Validation through CloudFront (HTTP) | CloudFront does it itself | |
| ACME endpoints | Console or CLI | |

Not covered: your own imported certificate, because its private key would have to pass through Terraform.

### Security & Compliance Guardrails

- The private key never leaves AWS, unless you set `exportable`.
- A new certificate is ready before the old one goes, so a change causes no gap.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered. AWS refuses to delete a certificate that is in use. |
| Backup | Not needed: AWS can issue a new one. |
| Encryption | AWS protects the private key. There is no KMS setting. |
| Encryption in transit | This is what the certificate is for. The TLS version is a setting of the load balancer or CloudFront. |
| Logging | Not offered. Changes are in CloudTrail. |
| Alarms | Off. `alarms` for the days that are left, `alerts` for events. |
| IAM | The module makes no role. |
| Public access | The names are in a public list, unless `transparency_log = false`. |
| High availability | Regional, run by AWS. |
| Secrets | None in the state. |
| Cost | Free. `exportable` and `private_ca` are paid: [prices](https://aws.amazon.com/certificate-manager/pricing/). |

#### Alarms and alerts

| Kind | Key | When |
| --- | --- | --- |
| Alarm | `days_to_expiry` | Fewer than 30 days are left. AWS normally renews 60 days before the end |
| Alert | `expiring`, `expired` | The certificate ends soon, or has ended |
| Alert | `action_required` | AWS cannot renew it, mostly because the validation record is gone |
| Alert | `available` | It was issued or renewed |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no resource is deprecated in provider 6.75.0, and ACM is on none of the AWS maintenance, sunset or shutdown lists. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "web"
  domain_name = "example.com"
  zone_id     = "Z0123456789ABCDEFGHIJ"
}
```

### Complete Production Example

A certificate for names in two zones, one for CloudFront, and one for a domain at another DNS service.

These cannot be combined: `zone_id` with `dns_elsewhere`, `email` or `private_ca`; `exportable` and `private_ca`; `email_domain` without `email`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "certificates"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-certificates" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "certificates"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "com"
  domain_name = "example.com"
  type        = "public"
}

module "second_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "net"
  domain_name = "example.net"
  type        = "public"
}

module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "web"
  tags             = { Team = "web" }
  domain_name      = "example.com"
  other_names      = ["*.example.com", "www.example.net"]
  zone_id          = module.zone.id
  other_zone_ids   = { "www.example.net" = module.second_zone.id }
  key_algorithm    = "EC_prime256v1"
  exportable       = false
  transparency_log = true
  wait_minutes     = 60

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { days_to_expiry = 25 }
  }

  alerts = {
    renewal = { sns_topic_arn = module.alerts.arn, events = ["expiring", "expired", "action_required"] }
    issued  = { sns_topic_arn = module.alerts.arn, events = ["available"], enabled = false }
  }
}

module "cloudfront_certificate" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "cdn"
  domain_name = "cdn.example.com"
  zone_id     = module.zone.id
}

module "partner_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "partner"
  domain_name  = "shop.example.org"
  validation   = "dns_elsewhere"
  wait_minutes = 0
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `domain_name` | Main name, at most 64 characters. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `other_names` | More names. | `list(string)` | `[]` | No |
| `validation` | `dns`, `dns_elsewhere` or `email`. | `string` | `"dns"` | No |
| `zone_id` | Zone for the validation records. **Needed with `dns`.** | `string` | `null` | No |
| `other_zone_ids` | Name to zone, for names in another zone. | `map(string)` | `{}` | No |
| `email_domain` | Domain that gets the mail. | `string` | `null` | No |
| `wait_minutes` | How long an apply waits. 0: not at all. | `number` | `75` | No |
| `key_algorithm` | `RSA_2048`, `EC_prime256v1` or `EC_secp384r1`. | `string` | `"RSA_2048"` | No |
| `exportable` | Allow the download with the private key. Paid. | `bool` | `false` | No |
| `transparency_log` | Write it into the public list. | `bool` | `true` | No |
| `private_ca` | `{ arn, renew_days_before }` of your own authority. | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["expiring", "expired", "action_required"], enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The same as `arn`: ACM has no other ID. | No |
| `arn` | ARN, ready when the certificate is issued. For `certificate_arn` of other modules. | No |
| `validation_records` | Name to `{ name, type, ttl, values }`. For another DNS service. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |
| `alert_rule_arns` | Label to the ARN of its rule. For the policy of the SNS topic. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| A name, `validation`, `key_algorithm`, `exportable`, `private_ca` | A new certificate. The old one goes after everything uses the new one |
| `transparency_log`, `renew_days_before` | In place |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| The apply waits and then stops | The zone is not the one that the internet sees | Compare `name_servers` of the zone with your registrar |
| `CAA` error | A `CAA` record does not allow `amazon.com` | Add `0 issue "amazon.com"` |
| The certificate is not renewed | The record is gone, or nothing uses the certificate | See the alarm |
| Another certificate cannot be renewed after a destroy | Two certificates for the same name share one record | Apply the other one again: it writes the record |

AWS starts with 10 names for each certificate, and 2,500 certificates. Both can be raised.

### Sandbox test

`tests/sandbox` asks for a real certificate in a zone of yours. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).
Pass `-var sandbox_domain=<domain>` and `-var sandbox_zone_id=<ID of its public zone>`. The names stay in the public list of certificates.

## AWS References

- DNS validation: https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html
- Renewal: https://docs.aws.amazon.com/acm/latest/userguide/managed-renewal.html
- Export: https://docs.aws.amazon.com/acm/latest/userguide/acm-exportable-certificates.html
- Events: https://docs.aws.amazon.com/acm/latest/userguide/supported-events.html
