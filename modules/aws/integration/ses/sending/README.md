# AWS SES Sending Module

Lets a domain or an email address send mail with Amazon SES: the identity with DKIM, one configuration set with safe settings, the
list of DNS records that you must create, and the rights for your app.

With only the required inputs you get a domain with 2048-bit DKIM, mail that leaves only over TLS, no more mail to addresses that
bounced or complained, and bounces by email. Nothing with a fixed price is on.

**It sends nothing until two things are done by you:** create the DNS records, and leave the [sandbox](#leave-the-sandbox).

### Architecture & Managed Resources

```mermaid
flowchart LR
  input[identity] --> id[aws_sesv2_email_identity.this]
  set[aws_sesv2_configuration_set.this] -->|default set| id
  id -->|dns_records| dns["Your zone, network/route53/zone"]
  dns -->|AWS checks the records| id
  other[senders: other accounts] --> policy["aws_sesv2_email_identity_policy.this[0]"] --> id
  id -->|arn| cognito[security/cognito]
  set -->|configuration_set_name| cognito
  id -->|sender_policy_json| role[security/iam/role of your app]
  set --> events["aws_sesv2_configuration_set_event_destination.this[label]"]
  events --> targets[SNS, Firehose, EventBridge or CloudWatch]
  set -->|bounce and complaint rate| alarms[observability/cloudwatch/alarm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_sesv2_email_identity.this` | Always | `identity` |
| `aws_sesv2_email_identity_feedback_attributes.this` | Always | `forward_feedback_by_email` |
| `aws_sesv2_configuration_set.this` | Always | `require_tls`, `sending_enabled`, `max_delivery_seconds`, `suppressed_reasons`, `reputation_metrics`, `tracking`, `dedicated_ips`, `deliverability_manager` |
| `aws_sesv2_email_identity_mail_from_attributes.this[0]` | With `mail_from` | `mail_from` |
| `aws_sesv2_email_identity_policy.this[0]` | With `senders` or `cognito_user_pools` | `senders`, `cognito_user_pools` |
| `aws_sesv2_configuration_set_event_destination.this["<label>"]` | One for each entry | `event_destinations` |
| Role for Firehose, from `security/iam/role` | When an entry uses `firehose` | `role`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_sesv2_dedicated_ip_pool.this[0]`, `aws_sesv2_dedicated_ip_assignment.this["<label>"]` | With `dedicated_ips.type` | `dedicated_ips` |
| `aws_sesv2_contact_list.this[0]` | With `contact_list` | `contact_list` |
| `aws_cloudcontrolapi_resource.template["<label>"]` | One for each entry | `templates` |
| `aws_sesv2_tenant.this["<label>"]` and its associations | One for each entry | `tenants` |
| `aws_sesv2_multi_region_endpoint.this[0]` | With `global_endpoint` | `global_endpoint` |
| Alarms from `observability/cloudwatch/alarm` | With `alarms.create` | `alarms` |

- The data source `aws_cloudcontrolapi_resource` reads the DKIM records from AWS. The end of these records differs by Region **and**
  by identity, AWS says to never write it by hand, and the SES resource of the provider does not return it.
- The associations of a tenant wait for the templates (`depends_on`), because they use the name and not an attribute.

#### SES API v1 or v2

**v1 (`aws_ses_*`) is not deprecated, but v2 (`aws_sesv2_*`) is where AWS adds everything new. Use v2 for sending and Mail Manager for
receiving. This module and [`ses/receiving`](../receiving) use no `aws_ses_*` resource, and you need none.** Checked on 2026-12-24:

- SES is on none of the AWS lists for [maintenance](https://docs.aws.amazon.com/general/latest/gr/maintenance_services.html),
  [sunset](https://docs.aws.amazon.com/general/latest/gr/sunset_services.html) and
  [shutdown](https://docs.aws.amazon.com/general/latest/gr/full_shutdown_services.html). Neither the
  [v1 reference](https://docs.aws.amazon.com/ses/latest/APIReference/Welcome.html), the
  [CLI page of v1](https://docs.aws.amazon.com/cli/latest/reference/ses/index.html) nor the
  [SDK page](https://docs.aws.amazon.com/ses/latest/dg/sdk-general-information-section.html) has an end date. Provider 6.75.0 marks no
  `aws_ses_*` resource or argument as deprecated.
- AWS moves its guide to v2 ([history](https://docs.aws.amazon.com/ses/latest/dg/doc-history.html), October 2026), and for mails above
  10 MB it says "consider migrating to the SES v2 API": v1 takes 10 MB, v2 takes 40 MB
  ([quotas](https://docs.aws.amazon.com/ses/latest/dg/quotas.html)).
- Tenants, global endpoints, contact lists, dedicated IP pools, Virtual Deliverability Manager and suppression exist only in the
  [v2 API](https://docs.aws.amazon.com/ses/latest/APIReference-V2/API_Operations.html). Receipt rules and `SendBounce` exist only in the
  [v1 API](https://docs.aws.amazon.com/ses/latest/APIReference/API_Operations.html). So v2 alone does not receive mail: Mail Manager,
  [an API of its own](https://docs.aws.amazon.com/sesmailmanager/latest/APIReference/API_Operations.html), does.
- **Do not manage one identity or configuration set with both.** Both APIs change the same object in AWS, so two resources would
  undo each other.

| v1 resource | Replaced by | What is missing without v1 |
| --- | --- | --- |
| `aws_ses_domain_identity`, `aws_ses_email_identity` | `aws_sesv2_email_identity` | Nothing. v1 checks a TXT record, v2 checks DKIM |
| `aws_ses_domain_dkim` | `aws_sesv2_email_identity` (`dkim_signing_attributes`) | Nothing. v2 can also choose the key length |
| `aws_ses_domain_identity_verification` | No resource | Terraform does not wait until the domain is verified. This module has a [second step](#two-steps) in its place |
| `aws_ses_domain_mail_from` | `aws_sesv2_email_identity_mail_from_attributes` | Nothing |
| `aws_ses_identity_policy` | `aws_sesv2_email_identity_policy` | Nothing |
| `aws_ses_identity_notification_topic` | `aws_sesv2_configuration_set_event_destination`, `aws_sesv2_email_identity_feedback_attributes` | SNS messages for one identity whatever configuration set a mail names. With v2 the events belong to the configuration set |
| `aws_ses_configuration_set` | `aws_sesv2_configuration_set` | Nothing |
| `aws_ses_event_destination` | `aws_sesv2_configuration_set_event_destination` | Nothing. v2 also has EventBridge |
| `aws_ses_template` | v2 has `CreateEmailTemplate`, but the provider has no `aws_sesv2` resource | Nothing here: `templates` uses the type [`AWS::SES::Template`](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-resource-ses-template.html) through `aws_cloudcontrolapi_resource` |
| `aws_ses_receipt_rule_set`, `aws_ses_active_receipt_rule_set` | `aws_mailmanager_rule_set`, `aws_mailmanager_ingress_point` | Nothing. The MX record chooses the endpoint, so no set is "active" |
| `aws_ses_receipt_rule` | `aws_mailmanager_rule_set` | Receiving without a fixed price, and a free check for spam and viruses. In Mail Manager an open endpoint has a monthly price, and spam and virus checks are paid [Add Ons](https://docs.aws.amazon.com/ses/latest/dg/eb-addons.html) |
| `aws_ses_receipt_filter` | `aws_mailmanager_traffic_policy` | Nothing |

The one real reason for v1 is a small inbox that must cost nothing while idle. The data sources `aws_ses_*` have the same
replacements, and the action `aws_ses_send_email` only sends a test mail. In apps, `SendBounce` has no v2 call; the action `bounce` of
[`ses/receiving`](../receiving) does it.

#### Two steps

AWS refuses some settings until the domain is verified.

1. Apply with the identity. Create every record of `dns_records`, for example with `aws_route53_record` as in the
   [complete example](#complete-production-example).
2. Wait until the console shows **Verified**. It can take up to 72 hours. For an email address, click the link that AWS sends.
3. Then add `senders`, `cognito_user_pools` and `tracking`, and set `mail_from.reject_without_mx = true` if you want it. Apply again.

#### Leave the sandbox

A new account can send only to verified addresses, 200 mails a day and 1 a second. Terraform cannot change this. Ask AWS once for each
account **and** Region, best after the domain is verified. The answer comes within 96 hours:

```bash
aws sesv2 put-account-details --production-access-enabled --mail-type TRANSACTIONAL \
  --website-url https://example.com --additional-contact-email-addresses ops@example.com --contact-language EN
```

Or use **Request production access** on the page **Get set up** of the SES console. See
[the AWS page](https://docs.aws.amazon.com/ses/latest/dg/request-production-access.html).

#### DNS records

The module creates no record. `dns_records` has every record with a fixed key, ready for `aws_route53_record` in a zone of
`network/route53/zone`, or for any other DNS service.

| Key | Type | When | Why |
| --- | --- | --- | --- |
| `dkim_1`, `dkim_2`, `dkim_3` | CNAME | The identity is a domain | Proves that the domain is yours, and signs each mail |
| `mail_from_mx`, `mail_from_spf` | MX, TXT | With `mail_from` | SPF for your own domain. This name must have only this one MX record |
| `dmarc` | TXT | A domain, unless `dmarc = null` | Tells others what to do with forged mail. A domain may have only one |
| `tracking` | CNAME | With `tracking` | Your own domain in tracked links |

- Without `mail_from` you need no SPF record: AWS uses its own domain, which has one.
- Start with `dmarc.policy = "none"`, read the reports, and only then use `quarantine` or `reject`: it is for all mail of the domain,
  also from other systems.

#### Choosing inputs

| You need | Use |
| --- | --- |
| An app of this account that sends | `sender_policy_json` on its role |
| Login mails of Cognito | `arn` as `email.ses_identity_arn` and `configuration_set_name` as `email.configuration_set` of `security/cognito` |
| Login mails of Cognito in a Region without SES, such as `me-central-1` | The same, and `cognito_user_pools`, see [Cognito](#cognito) |
| Another account that sends with your domain | `senders` |
| News and order mails with a separate reputation | Two calls with two subdomains, such as `news.example.com` and `shop.example.com` |
| A message for each bounce | `event_destinations` with `sns` |
| All events in S3 or Redshift | `event_destinations` with `firehose` |
| Mails for many customers | `tenants` |
| A login for an old app that knows only SMTP | [What this module cannot set](#what-this-module-cannot-set), or `ses/receiving` with `connection.type = "password"` |

#### Cognito

In most Regions the identity needs no policy: Cognito uses a role of its own. In a Region that has Cognito but not SES, such as Canada West
(Calgary), Mexico, Hong Kong or the UAE, the identity is in another Region, and its policy must allow Cognito of the Region of the pool.
`cognito_user_pools` does this, only for the account and pool in the ARN. While the pool does not exist, use `userpool/*`. The identity
must be in the first Region that [AWS lists](https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-email.html) for the pool.

#### Events

- **SNS:** a standard topic in the same Region. Pass `ready_arn` of `integration/sns`, which waits for the policy of the topic: AWS may check it
  at once, and events before it are lost. The policy must allow `ses.amazonaws.com`, and so must its key
  (`kms:GenerateDataKey`, `kms:Decrypt`). The complete example shows both.
- **Firehose:** a stream in the same Region. The module makes a role that writes only to your streams and that only this configuration
  set can use.
- **EventBridge:** AWS allows only the default bus.
- **CloudWatch:** each combination of event, dimension and value is a metric that costs money. Do not use values that are always new.
- AWS does not apply the configuration set to mail that another account sends with your identity. The other account must name its own.
- `OPEN` and `CLICK` change your mails: AWS adds a picture and changes the links.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. Each account must verify the domain |
| Use it from another account | `senders`. The other account gives the ARN of this identity when it sends, in the same Region, and needs the rights in its own IAM policy. It must be out of the sandbox itself |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with its own DKIM records, sandbox request and `mail_from` domain, and with `dmarc = null` in the second call |
| Copy it to other Regions | AWS copies nothing. For one address with two Regions use `global_endpoint` and a second call with the same `application`, `environment` and `name` |

#### Plans

A pricing plan belongs to the account and Region, not to this module, and Terraform cannot choose it. **A new account starts on the paid
plan Essentials.** See [`account-settings/ses`](../../../account-settings/ses#plans) for how to change that. The plan turns nothing on by
itself. What each input costs:

| Input | No plan (à la carte) | Essentials | Pro | Enterprise |
| --- | --- | --- | --- | --- |
| The defaults | Price for each mail | Yes | Yes | Yes |
| `deliverability_manager`, when the account has it on | Extra price | Yes | Yes | Yes |
| `dedicated_ips` with `managed` | Extra price | Extra price | Yes | Yes |
| `dedicated_ips` with `standard` | Extra price | Extra price | Extra price | Extra price |
| `global_endpoint`, `tenants` | Extra price | Extra price | Extra price | Yes, 1,000 tenants |

See the [prices](https://aws.amazon.com/ses/pricing/). No input fails on a lower plan: AWS then takes the extra price. To go back,
remove the input. Addresses of a managed pool are given back at once.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_sesv2_email_identity` | `email_identity` | `identity` |
| | `configuration_set_name` | Always the configuration set of this module |
| | `dkim_signing_attributes.next_signing_key_length` | Always `RSA_2048_BIT`, the longest |
| | `domain_signing_private_key`, `domain_signing_selector` | Not used, see [Not covered](#not-covered) |
| `aws_sesv2_email_identity_mail_from_attributes` | `mail_from_domain`, `behavior_on_mx_failure` | `mail_from` |
| `aws_sesv2_email_identity_feedback_attributes` | `email_forwarding_enabled` | `forward_feedback_by_email` |
| `aws_sesv2_email_identity_policy` | `policy`, `policy_name` | `senders`, `cognito_user_pools`; the name is always `senders` |
| `aws_sesv2_configuration_set` | `configuration_set_name` | `application`, `environment`, `name` |
| | `delivery_options` | `require_tls`, `max_delivery_seconds`, `dedicated_ips` |
| | `reputation_options`, `sending_options`, `suppression_options` | `reputation_metrics` or `alarms.create`, `sending_enabled`, `suppressed_reasons` |
| | `tracking_options`, `vdm_options` | `tracking`, `deliverability_manager` |
| `aws_sesv2_configuration_set_event_destination` | All, except `pinpoint_destination` | `event_destinations`, `role` |
| `aws_sesv2_dedicated_ip_pool`, `_assignment` | `pool_name`, `scaling_mode`, `ip`, `destination_pool_name` | `dedicated_ips` |
| `aws_sesv2_contact_list` | `description`, `topic` | `contact_list` |
| `aws_sesv2_tenant`, `_resource_association` | `tenant_name`, `resource_arn` | `tenants` |
| `aws_sesv2_multi_region_endpoint` | `endpoint_name`, `details` | `global_endpoint` |
| `aws_cloudcontrolapi_resource` | `type_name`, `desired_state` | `templates` |
| All | `tags` | `tags` plus the governance tags |
| All | `region`, `timeouts` | Not inputs: the Region of the provider, and the default times |

#### Not covered

| Left out | Reason |
| --- | --- |
| Own DKIM key (BYODKIM) | The private key would be in the Terraform state. The provider has no write-only argument for it |
| `pinpoint_destination` | Amazon Pinpoint was shut down on October 30, 2026 |
| SMTP user names and passwords | They come from an IAM access key, which would be in the state |
| A set with no suppression at all (`suppressed_reasons = []`) | The provider sends it only when it creates the set, not on a change |
| DKIM with 1024 bits | Weaker. AWS always prefers 2048 |
| `role_arn` and `type_version_id` of `aws_cloudcontrolapi_resource` | Not needed: the provider's own role makes the template |

#### What this module cannot set

The Terraform provider has no argument for these (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Leave the sandbox | [Leave the sandbox](#leave-the-sandbox) | Needed before real mail |
| Pricing plan | `aws sesv2 put-account-pricing-attributes --plan NONE` | See [Plans](#plans) |
| Archive of sent mail | `aws sesv2 put-configuration-set-archiving-options --configuration-set-name <name> --archive-arn <arn>`, with `archive_arn` of `ses/receiving` | Only when you must keep mails |
| SMTP password | SES console, **SMTP settings**, then store it in a secret by hand | Use the API with a role where you can |
| Same DKIM records in a second Region (Deterministic Easy DKIM) | `aws sesv2 create-email-identity --dkim-signing-attributes DomainSigningAttributesOrigin=AWS_SES_US_EAST_1` | Not needed: a second call has its own records |
| S/MIME, message threading, contact list of a configuration set | `aws sesv2 update-configuration-set` | |
| Shared IP addresses of other Regions (`SharedPoolDeliveryMode`) | `aws sesv2 put-configuration-set-delivery-options` | Name also the TLS policy in the command |
| Automatic check of addresses (paid) | `aws sesv2 put-configuration-set-suppression-options` | |
| Suppression list and reputation policy of a tenant | `aws sesv2 put-tenant-suppression-attributes`, `update-reputation-entity-policy` | AWS starts with the policy "Standard" |

#### What Terraform does not show

- If the domain is verified, if the account is in the sandbox, and if AWS has paused sending.
- The contacts in the list, and the addresses on the suppression list.

### Security & Compliance Guardrails

- **TLS is required by default.** A server without TLS gets no mail, and you get a bounce.
- **Only this account may send.** `senders` needs exact accounts, roles or users, never `*`. `cognito_user_pools` always limits the account and
  the user pool.
- **No secret.** DKIM uses keys of AWS, and there is no input for a key or password.
- **Bad addresses are stopped**, before they hurt the reputation of the whole account.
- **Templates and names are not secret.** Never write a password into a template.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. A deleted identity must be verified again. AWS refuses to delete one that a tenant still uses |
| Backup and recovery | Nothing to back up: the code is the copy. Contacts are not in the code: read them with `aws sesv2 list-contacts`, or keep them in your app |
| KMS encryption | AWS always encrypts with its own key. SES has no choice of a key for sending, so there is no input |
| Encryption in transit | The API has only HTTPS. Mail to other servers needs TLS, `require_tls = false` turns that off |
| Logs | SES writes no log group for sending. `event_destinations` is the log of each mail. CloudTrail has the API calls |
| Alarms and alerts | `alarms` for bounce and complaint rate, off by default. `event_destinations` for single events. No `alerts`: SES sends no event when AWS pauses an account |
| IAM | A role only for Firehose, for your streams only. You can add policies and a boundary, or bring your own |
| Public access | None: a resource policy exists only with `senders` or `cognito_user_pools` |
| High availability | More than one zone, managed by AWS. A second Region with `global_endpoint`, off by default |
| Secrets | None |
| Cost | Mail has a price for each recipient. Everything with a fixed price is off by default |

#### Alarms

Off by default. They need `reputation_metrics`, which `alarms.create` turns on, and which CloudWatch charges for.

| Key | Fires when | Default |
| --- | --- | --- |
| `bounce_rate` | This share or more of the mails bounced | `0.02` (2 %) |
| `complaint_rate` | This share or more were reported as spam | `0.001` (0.1 %) |

These are the highest rates that [AWS recommends](https://docs.aws.amazon.com/ses/latest/dg/reputationdashboard-cloudwatch-alarm.html).
Above them AWS may pause the whole account. For all mail of the account use [`account-settings/ses`](../../../account-settings/ses).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The role that runs Terraform also needs `cloudformation:GetResource`, and with `templates` also `cloudformation:CreateResource`,
`UpdateResource`, `DeleteResource` and `GetResourceRequestStatus`, because Cloud Control reads the DKIM records and makes the templates.

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "email" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/sending?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "email"
  identity    = "dev.example.com"
}

output "dns_records" {
  description = "Create these records in the zone of the domain. AWS verifies the domain with them."
  value       = module.email.dns_records
}
```

### Complete Production Example

1. `email` uses every input: own MAIL FROM domain, DMARC, events to SNS, Firehose, EventBridge and CloudWatch, own IP addresses, a list,
   a template, two tenants, a second Region and alarms.
2. `email_ireland` is the same identity in the second Region, for the global endpoint.
3. The records go into an existing zone, and `orders_role` may send.

**Two steps:** apply, wait until the domain is verified in both Regions, then set `domain_is_verified = true` and apply again. The zone
`example.com`, the Firehose stream, both IAM policies and the CloudFront distribution must exist. All IDs are placeholders. Own IP
addresses, the global endpoint and Virtual Deliverability Manager are paid, see [Plans](#plans).

`role` with `managed_policy_arns`, `dedicated_ips.type` with `pool_name`, and `addresses` with `managed` cannot be combined.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = local.region
}

provider "aws" {
  alias  = "ireland"
  region = local.second_region
}

variable "domain_is_verified" {
  description = "false on the first apply. Set true when the console shows the domain as verified in both Regions, and apply again."
  type        = bool
  default     = false
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  region          = "us-east-1"
  second_region   = "eu-west-1"
  domain          = "shop.example.com"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-email-events"

  templates = {
    welcome = {
      subject = "Welcome, {{name}}"
      html    = "<p>Hello {{name}}, your shop account is ready.</p>"
      text    = "Hello {{name}}, your shop account is ready."
    }
  }
}

data "aws_route53_zone" "example" {
  name = "example.com"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "email"

  service_principals = {
    ses = {
      service            = "ses.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "email_events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "email-events"
  kms_key_arn = module.kms.arn

  policy_statements = {
    SesAndAlarms = {
      actions            = ["SNS:Publish"]
      service_principals = ["ses.amazonaws.com", "cloudwatch.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "email" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/sending?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "email"
  tags        = { Team = "shop" }
  identity    = local.domain

  mail_from = {
    domain            = "bounce.${local.domain}"
    reject_without_mx = var.domain_is_verified
  }

  dmarc = {
    policy         = "quarantine"
    report_address = "dmarc@example.com"
  }

  forward_feedback_by_email = false
  require_tls               = true
  sending_enabled           = true
  max_delivery_seconds      = 3600
  suppressed_reasons        = ["BOUNCE", "COMPLAINT"]
  reputation_metrics        = true

  senders = var.domain_is_verified ? {
    Partner = {
      arns           = ["arn:aws:iam::${local.partner_account}:root"]
      from_addresses = ["partner-*@${local.domain}"]
    }
  } : {}

  cognito_user_pools = var.domain_is_verified ? {
    ShopLogin = "arn:aws:cognito-idp:mx-central-1:${local.account_id}:userpool/*"
  } : {}

  tracking = var.domain_is_verified ? {
    domain          = "click.${local.domain}"
    https           = "required"
    cdn_domain_name = "d111111abcdef8.cloudfront.net"
  } : null

  event_destinations = {
    problems = {
      events = ["BOUNCE", "COMPLAINT", "REJECT", "RENDERING_FAILURE", "DELIVERY_DELAY"]
      sns    = { topic_arn = module.email_events.ready_arn }
    }

    history = {
      events   = ["SEND", "DELIVERY", "BOUNCE", "COMPLAINT", "OPEN", "CLICK"]
      firehose = { stream_arn = "arn:aws:firehose:${local.region}:${local.account_id}:deliverystream/shop-prod-email-history" }
    }

    rules = {
      events       = ["SUBSCRIPTION"]
      event_bridge = true
      enabled      = true
    }

    campaigns = {
      events     = ["DELIVERY", "OPEN", "CLICK"]
      cloudwatch = { campaign = { source = "message_tag", default_value = "none" } }
    }
  }

  role                     = null
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/email-extra"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  dedicated_ips = {
    type = "managed"
  }

  deliverability_manager = {
    engagement_metrics        = false
    optimized_shared_delivery = true
  }

  contact_list = {
    description = "Customers of the shop."
    topics = {
      offers = {
        display_name          = "Offers"
        description           = "Our offers, once a week."
        subscribed_by_default = false
      }
    }
  }

  templates       = local.templates
  tenants         = ["store-north", "store-south"]
  global_endpoint = { secondary_region = local.second_region }

  alarms = {
    create        = true
    sns_topic_arn = module.email_events.arn
    disabled      = []
    thresholds    = { bounce_rate = 0.015 }
  }
}

module "email_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/sending?ref=<version>"
  providers = { aws = aws.ireland }

  application          = "shop"
  environment          = "prod"
  name                 = "email"
  identity             = local.domain
  mail_from            = { domain = "bounce-eu.${local.domain}" }
  dmarc                = null
  max_delivery_seconds = 3600
  templates            = local.templates
}

resource "aws_route53_record" "email" {
  for_each = module.email.dns_records

  zone_id = data.aws_route53_zone.example.zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = each.value.ttl
  records = each.value.records
}

resource "aws_route53_record" "email_ireland" {
  for_each = module.email_ireland.dns_records

  zone_id = data.aws_route53_zone.example.zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = each.value.ttl
  records = each.value.records
}

module "orders_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    send-mail = { json = module.email.sender_policy_json }
  }
}

output "app_settings" {
  description = "What the app needs to send: the configuration set, the template and the global endpoint."
  value = {
    configuration_set = module.email.configuration_set_name
    welcome_template  = module.email.template_names["welcome"]
    endpoint_id       = module.email.global_endpoint_id
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 64 characters | `string` | `**Required**` | Yes |
| `identity` | Domain in lowercase, or one email address. **A change replaces the identity** | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `mail_from` | `{ domain, reject_without_mx = false }`. `domain` is a subdomain of the identity | `object({...})` | `null` | No |
| `dmarc` | `{ policy = "none", report_address }`. `null` leaves the record out | `object({...})` | `{}` | No |
| `forward_feedback_by_email` | Bounces and complaints as emails. `false` needs both in `event_destinations` | `bool` | `true` | No |
| `senders` | Label to `{ arns, from_addresses = [] }`: other accounts that may send. Only for a verified identity | `map(object({...}))` | `{}` | No |
| `cognito_user_pools` | Label to the ARN of a user pool in a Region without SES, see [Cognito](#cognito) | `map(string)` | `{}` | No |
| `require_tls` | Send only over TLS | `bool` | `true` | No |
| `sending_enabled` | `false` stops all mail of the configuration set | `bool` | `true` | No |
| `max_delivery_seconds` | How long AWS tries, 300 to 50400 | `number` | `null` | No |
| `suppressed_reasons` | `BOUNCE`, `COMPLAINT` or both. `null` uses the setting of the account | `set(string)` | `["BOUNCE", "COMPLAINT"]` | No |
| `reputation_metrics` | Bounce and complaint rate as CloudWatch metrics, which cost money | `bool` | `false` | No |
| `tracking` | `{ domain, https = "required", cdn_domain_name }`. `https` is `required`, `open_only` or `optional` | `object({...})` | `null` | No |
| `event_destinations` | Label to `{ events, enabled = true }` and one of `sns = { topic_arn }`, `firehose = { stream_arn }`, `event_bridge = true`, `cloudwatch = { <dimension> = { source = "message_tag", default_value } }` | `map(object({...}))` | `{}` | No |
| `role` | `{ arn }` of an own role for Firehose | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Boundary for the role of the module | `string` | `null` | No |
| `dedicated_ips` | `{ type = "managed" }`, `{ type = "standard", addresses }` or `{ pool_name }`. **Paid** | `object({...})` | `null` | No |
| `deliverability_manager` | `{ engagement_metrics, optimized_shared_delivery }`, only when the account has it on | `object({...})` | `null` | No |
| `contact_list` | `{ description, topics = { <name> = { display_name, description, subscribed_by_default = false } } }`. One for each account | `object({...})` | `null` | No |
| `templates` | Label to `{ subject, html, text }` | `map(object({...}))` | `{}` | No |
| `tenants` | Labels of customers or teams with a reputation of their own. **Can cost money** | `set(string)` | `[]` | No |
| `global_endpoint` | `{ secondary_region }`. **Paid. A change replaces the endpoint** | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The domain or email address | No |
| `arn` | ARN of the identity, for `email.ses_identity_arn` of `security/cognito`, `send.identity_arns` of `ses/receiving` and other accounts | No |
| `configuration_set_name` | For `email.configuration_set` of `security/cognito`, and for your app | No |
| `configuration_set_arn` | For `send.configuration_set_arns` in the rules of `ses/receiving` | No |
| `dns_records` | Key to `{ name, type, ttl, records }`, for `aws_route53_record`, see [DNS records](#dns-records) | No |
| `sender_policy_json` | Sends with this identity only. For `inline_policies` of `security/iam/role` | No |
| `template_names` | Label to the name in AWS, for your app | No |
| `global_endpoint_id` | `EndpointId` for your app. `null` without `global_endpoint` | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `identity` | **A new identity, which must be verified again.** Mail stops until then |
| `application`, `environment`, `name` | New configuration set, pool, list, templates, tenants and endpoint. **The contacts are lost.** The identity stays |
| `dedicated_ips.type`, `global_endpoint` | A new pool or endpoint. New IP addresses must warm up again |
| `tags` with `global_endpoint` | **A new endpoint with a new ID**: AWS cannot change its tags |
| `sending_enabled` | If a function paused the set by itself, the next apply turns it on again |
| `contact_list` removed | **All contacts are deleted** |
| Everything else | In place |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `MessageRejected: Email address is not verified` | The domain is not verified in this Region, or the account is in the sandbox | [Two steps](#two-steps), [Leave the sandbox](#leave-the-sandbox) |
| The apply of `senders`, `cognito_user_pools` or `tracking` fails | The identity is not verified yet | [Two steps](#two-steps) |
| `AlreadyExistsException` for the contact list | The account has one already | Only one call may have `contact_list` |
| DKIM stays pending | Records are missing, or the DNS service added the domain twice to the name | Compare DNS with `dns_records` |
| MAIL FROM stays pending | More than one MX record on that name, or it is used elsewhere | Use a name only for this |
| No events arrive | The topic or its key does not allow SES, or the mail names another configuration set | The complete example shows both policies |
| Mails go to the spam folder | No DMARC, a new domain, or bad rates | `dmarc`, `mail_from`, `alarms` |
| Cloud Control says `AccessDenied` | The role of Terraform lacks the CloudFormation actions | [Requirements](#requirements--providers) |

#### Quotas

10,000 identities, configuration sets and tenants in a Region, which AWS can raise. 10 event destinations for each set, 50 recipients for
each mail, 40 MB for each mail, 20,000 templates, 50 IP pools, and one contact list with 20 topics for each account. The policy with
`senders` and `cognito_user_pools` has at most 4 KB. See [the quotas](https://docs.aws.amazon.com/ses/latest/dg/quotas.html).

#### Sandbox test

`tests/sandbox` creates an identity for a domain that is never verified, then events, a template, a tenant and alarms, and removes them.
How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It sends no mail and does not test `senders`, `cognito_user_pools`, `tracking`, own IP addresses or a global endpoint, which need a verified domain or cost
  money.
- The KMS key stays in "Pending deletion" for 7 days.

Not confirmed without AWS: that Cloud Control returns the DKIM records right after the identity is created. The
[CloudFormation page](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-resource-ses-emailidentity.html)
lists them as return values.

## AWS References

- Identities: https://docs.aws.amazon.com/ses/latest/dg/creating-identities.html
- DKIM records and `SigningHostedZone`: https://docs.aws.amazon.com/ses/latest/dg/send-email-authentication-dkim-easy-managing.html
- MAIL FROM: https://docs.aws.amazon.com/ses/latest/dg/mail-from.html
- DMARC: https://docs.aws.amazon.com/ses/latest/dg/send-email-authentication-dmarc.html
- Other accounts: https://docs.aws.amazon.com/ses/latest/dg/sending-authorization-overview.html
- Configuration sets: https://docs.aws.amazon.com/ses/latest/dg/using-configuration-sets.html
- Tracking domain: https://docs.aws.amazon.com/ses/latest/dg/configure-custom-open-click-domains.html
- Role for Firehose: https://docs.aws.amazon.com/ses/latest/dg/event-publishing-add-event-destination-firehose.html
- Global endpoints: https://docs.aws.amazon.com/ses/latest/dg/global-endpoints.html
- Tenants: https://docs.aws.amazon.com/ses/latest/dg/tenants.html
- Contact lists: https://docs.aws.amazon.com/ses/latest/dg/sending-email-list-management.html
- Endpoints and DNS names: https://docs.aws.amazon.com/general/latest/gr/ses.html
