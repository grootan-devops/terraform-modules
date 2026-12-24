# AWS SES Receiving Module

Receives mail with Amazon SES Mail Manager: an SMTP endpoint, a list of who gets mail, and rules that store, forward or refuse each
mail. It does not use the older receipt rules of SES (API v1).

With only the required inputs you get a public endpoint for your domain that takes mail only over TLS 1.2 or newer, refuses every other
domain, and runs your rules with a role that has only the rights they need.

**This costs money while it does nothing.** A public open endpoint, the default, and an endpoint with certificates have a fixed price for
each month, also when `enabled = false`. An endpoint with a password has none. Nothing else with a cost of its own is on by default. See
[Plans](#plans).

### Architecture & Managed Resources

```mermaid
flowchart LR
  internet[Mail servers] -->|MX record from dns_records| ingress[aws_mailmanager_ingress_point.this]
  secret[security/secrets-manager] -->|connection.password_secret_arn| ingress
  policy[aws_mailmanager_traffic_policy.this] -->|who gets mail| ingress
  ingress --> rules[aws_mailmanager_rule_set.this]
  rules --> archive["aws_mailmanager_archive.this[0]"]
  rules --> relay["aws_mailmanager_relay.this[label]"] --> mailbox[Google Workspace, Microsoft 365 or your server]
  role["security/iam/role"] --> rules
  rules --> targets[S3, SNS, Lambda, SES]
  kms[security/kms] -->|kms_key_arn| archive
  ingress --> logs[CloudWatch Logs]
  rules --> logs
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_mailmanager_ingress_point.this` | Always | `connection`, `tls`, `fips`, `enabled` |
| `aws_mailmanager_traffic_policy.this` | Always | `allowed_recipients`, `allowed_sources`, `blocked_recipients`, `blocked_sources`, `max_message_size_mb`, `tls` |
| `aws_mailmanager_rule_set.this` | Always | `rules` |
| `aws_mailmanager_archive.this[0]` | With `archive` | `archive`, `encryption`, `kms_key_arn` |
| `aws_mailmanager_relay.this["<label>"]` | One for each entry | `relays` |
| Role, from `security/iam/role` | When a rule has `s3`, `sns`, `lambda`, `send` or `bounce` | `role`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| Log groups, `aws_cloudwatch_log_delivery_source`, `_destination` and `aws_cloudwatch_log_delivery` | With `mail_logs.create` | `mail_logs` |
| Alarms from `observability/cloudwatch/alarm` | With `alarms.create` | `alarms` |

Endpoint and archive wait for the key check (`depends_on`), so that nothing is made with a wrong key.

An archive or relay cannot be deleted while a rule uses it. So a new one is made first and the rules are changed before the old one goes
(`create_before_destroy`). The name of the archive ends with 6 characters that depend on the key, because two archives cannot have the same
name.

#### Order of work

1. Verify the domain with [`ses/sending`](../sending) if a rule uses `send` or `bounce`, or a relay without a login.
2. Store the passwords in their secrets by hand. AWS reads them when it makes the endpoint.
3. Apply this module, and send a test mail to `hostname`.
4. **Create the MX record of `dns_records` last.** From then on all mail of the domain arrives here, and a mail that no rule stores or
   sends is lost.

Test with a subdomain first.

#### Who may send to whom

Everything is refused unless it is allowed. A mail must match the recipient, the source and the TLS version. A block always wins.

| Input | Example | Meaning |
| --- | --- | --- |
| `allowed_recipients` | `@example.com` | Every address of the domain, but not of its subdomains |
| | `orders@example.com` | One address, without `orders+tag@` |
| | ARN of an address list | Up to 100,000 addresses. You make and fill the list by hand |
| | `*` | Everybody. Not for a public open endpoint |
| `allowed_sources` | `192.0.2.0/24`, `2001:db8::/32` | Only these servers. Empty: all |
| `blocked_recipients`, `blocked_sources` | `old@example.com`, `198.51.100.0/24` | Never |

- Refused mail costs nothing.
- `tls = "optional"` also takes mail from servers that cannot encrypt. That is some of the internet, mostly old servers.

#### How servers connect

| `connection.type` | For | Port | Fixed price |
| --- | --- | --- | --- |
| `open` (default) | The internet, with an MX record | 25 | Yes |
| `password` | Your apps, as an SMTP server that also sends | 25, 587 | No |
| `certificate` | Systems with a client certificate | 25 | Yes |

- **Password:** the user name is the output `id`. The secret has `{"password": "..."}`, a key of yours, and a policy that lets
  `ses.amazonaws.com` read it, see [Secrets](#secrets). To change it, store a new value. The old one also works until the next change.
- **Certificate:** `ca_certificates` has the certificates of your CA. They are public, so they may be in the code. Renew them before they
  expire.
- **`vpc_endpoint`** makes the endpoint private. The VPC endpoint must have the service `com.amazonaws.<region>.mail-manager-smtp.open`,
  `.auth` or `.mtls`, with `.fips` at the end when FIPS is on. It can have only one Mail Manager endpoint. Create it with
  `network/vpc-endpoint` or by hand.
- **FIPS:** in Regions of the US and Canada AWS wants it for `certificate` and a public `password`. The module sets it there.

#### Rules

Rules run in order for each recipient. `conditions` must all match. `unless` skips the rule when one matches.

| `property` | `operator`, the first is the default | `values` |
| --- | --- | --- |
| `RECIPIENT`, `MAIL_FROM`, `HELO`, `SENDER`, `FROM`, `SUBJECT`, `TO`, `CC` | `EQUALS`, `NOT_EQUALS`, `STARTS_WITH`, `ENDS_WITH`, `CONTAINS` | Up to 10 texts |
| A header such as `X-Spam` | The same | Up to 10 texts |
| `CN`, `SERIAL_NUMBER`, `SAN_RFC822_NAME`, `SAN_DNS_NAME`, `SAN_DIRECTORY_NAME`, `SAN_UNIFORM_RESOURCE_IDENTIFIER`, `SAN_IP_ADDRESS`, `SAN_REGISTERED_ID` | The same | Of the client certificate |
| `SPF`, `DKIM` | `EQUALS`, `NOT_EQUALS` | `PASS`, `FAIL`, `GRAY`, `PROCESSING_FAILED` |
| `DMARC_POLICY` | `EQUALS`, `NOT_EQUALS` | `NONE`, `QUARANTINE`, `REJECT`: what the sender's domain asks for, not the result |
| `SOURCE_IP` | `CIDR_MATCHES`, `NOT_CIDR_MATCHES` | IPv4 ranges. The provider refuses IPv6 here |
| `MESSAGE_SIZE` | `EQUALS`, `NOT_EQUALS`, `LESS_THAN`, `GREATER_THAN`, `LESS_THAN_OR_EQUAL`, `GREATER_THAN_OR_EQUAL` | One number of bytes, as text |
| `TLS`, `TLS_WRAPPED`, `READ_RECEIPT_REQUESTED` | `EQUALS` | `true` or `false`, as text |
| `RECIPIENT`, `MAIL_FROM`, `SENDER`, `FROM`, `TO`, `CC` | `IN_ADDRESS_LIST`, `NOT_IN_ADDRESS_LIST` | ARNs of address lists |

| Action | What it does | Role |
| --- | --- | --- |
| `add_header = { name, value }` | Adds a header. The name starts with `X-`. Later rules do not see it in their conditions | No |
| `archive = {}` | Stores the mail in the archive of this module, or in another one with `id` | No |
| `s3 = { bucket_arn, prefix, encrypted_bucket = { kms_key_arn } }` | Stores the mail as a file | Yes |
| `sns = { topic_arn, headers_only, base64, encrypted_topic = { kms_key_arn } }` | Sends the mail, at most 150 KB, or only its headers | Yes |
| `lambda = { function_arn, wait, retry_minutes }` | Calls a function. It gets the headers. With `wait = true` it can stop the mail, and must answer in 30 seconds | Yes |
| `relay = { to, keep_mail_from }` | Delivers the mail to another mail server from `relays` | No |
| `replace_recipients = [...]` | New recipients for the next actions | No |
| `send = { identity_arns, configuration_set_arns }` | Sends the mail on to its recipients, **only when its From address is one of your identities**, see below | Yes |
| `bounce = { sender, reason, smtp_code, status_code, message }` | Tells the sender that the mail was refused. Add `drop` after it | Yes |
| `drop = true` | Ends the rules for this recipient | No |

- `on_failure = "continue"` (default) goes on after an error, `"drop"` ends the rules. A mail can be lost with both: use `alarms`.
- **An archive or file first, then the delivery.** AWS stores the archive a little later and does not report a failure there.
- A mail to a mailbox goes through a relay, for example to `aspmx.l.google.com` for Google Workspace or
  `<domain>.mail.protection.outlook.com` for Microsoft 365. SES has no mailboxes of its own.
- **`send` is not for mail from outside.** A customer's mail has a From address that is not yours, so AWS refuses to send it. Use a relay for it,
  and `send` only with a condition on `FROM`, as in the complete example.
- `send.configuration_set_arns` must be set. Every identity of `ses/sending` has a default configuration set, and the action fails without
  the right to use it: pass the output `configuration_set_arn`. Write `[]` only for an identity without one. The plan stops when the field is
  missing, but it cannot see if `[]` is right.
- A relay without `login` needs two things: the other server must accept the
  [addresses of AWS](https://docs.aws.amazon.com/general/latest/gr/ses.html), and the domain of each recipient must be a verified identity.
- Topics and functions must be in this account and Region. A bucket can be elsewhere.

#### Secrets

The module takes only the ARN. Create the secret with `security/secrets-manager`, with your own key, and store the value by hand.

| Secret | Value | Actions in its policy for `ses.amazonaws.com` | `aws:SourceArn` |
| --- | --- | --- | --- |
| `connection.password_secret_arn` | `{"password": "..."}` | `secretsmanager:GetSecretValue` | `arn:aws:ses:<region>:<account>:mailmanager-ingress-point/*` |
| `relays[*].login.secret_arn` | `{"username": "...", "password": "..."}` | `GetSecretValue`, `DescribeSecret` | `arn:aws:ses:<region>:<account>:mailmanager-smtp-relay/*` |

Add `aws:SourceAccount` too. The key of the secret must allow `ses.amazonaws.com` to use `kms:Decrypt` and `kms:DescribeKey`, with
`aws:SourceAccount`. The [complete example](#complete-production-example) has the secret of a relay.

#### Key policy

`kms_key_arn` encrypts the archive, the certificates and the logs. It must be a symmetric key with key material of AWS.

| Who | Needs on the key | For |
| --- | --- | --- |
| `ses.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey`, `kms:DescribeKey`, with the condition `aws:PrincipalIsAWSService` = `true` | Archive |
| `ses.amazonaws.com` | `kms:Decrypt`, `kms:DescribeKey`, with the condition `aws:SourceAccount` | Certificates, and the key of a [secret](#secrets) |
| The role that runs Terraform, and who reads the archive | The same three | Archive |
| `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey`, with the condition `kms:EncryptionContext:aws:logs:arn` | `mail_logs` |

**The statement for the archive does not limit the account.** `aws:PrincipalIsAWSService` only says that an AWS service calls, so SES may
use the key also when it works for another account. AWS gives no better way: archiving
[supports neither](https://docs.aws.amazon.com/ses/latest/dg/eb-policies.html) `aws:SourceArn`, `aws:SourceAccount`, `aws:SourceOrgID` nor
`aws:SourceOrgPaths`, and [no encryption context](https://docs.aws.amazon.com/ses/latest/dg/encryption-rest.html) for the archive. With one
of these conditions the archive can stay empty without an error in the rule. So use a key only for this module, or `encryption = "aws_key"`,
and test a search in the archive before you trust it. One key for archive and secrets needs only this one statement for SES.

The key of a bucket or topic can be another one: name it in the action, and the role gets the right to use it.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Any server that may connect can send. For a bucket of another account, allow `role_arn` in the policy of the bucket and its key |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS. For a second path call the module in two Regions, and create one MX record that has both host names |

#### Plans

A pricing plan belongs to the account and Region, and Terraform cannot choose it. **A new account starts on the paid plan Essentials.** See
[`account-settings/ses`](../../../account-settings/ses#plans).

| What | No plan (à la carte) | Essentials | Pro | Enterprise |
| --- | --- | --- | --- | --- |
| Each mail | Price for each mail | Yes | Yes | Yes |
| `connection.type = "open"` | Fixed price | Fixed price | Fixed price | One endpoint, more at a fixed price |
| `connection.type = "password"` | Yes | Yes | Yes | Yes |
| `archive` | Price for size | Price for size | Price for size | Price for size |

The [price page](https://aws.amazon.com/ses/pricing/) names `certificate` with a fixed price without a plan, and as included in each plan.
No input fails on a lower plan. **A closed endpoint costs the same.** Only removing the module stops the price.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_mailmanager_ingress_point` | `type`, `ingress_point_configuration`, `network_configuration` | `connection` |
| | `tls_policy`, `status_to_update` | `tls` and `fips`, `enabled` |
| | `rule_set_id`, `traffic_policy_id` | Always those of this module |
| | `smtp_password_wo`, `smtp_password_wo_version` | Not used, see [Not covered](#not-covered) |
| `aws_mailmanager_traffic_policy` | `policy_statement` | `allowed_*`, `blocked_*`, `tls` |
| | `default_action`, `max_message_size_bytes` | Always `DENY`; `max_message_size_mb` |
| `aws_mailmanager_rule_set` | `rule` | `rules` |
| | `deliver_to_mailbox`, `deliver_to_q_business`, `analysis` | Not used, see [Not covered](#not-covered) |
| `aws_mailmanager_archive` | `retention`, `kms_key_arn` | `archive.retention`, `kms_key_arn` |
| `aws_mailmanager_relay` | `server_name`, `server_port`, `authentication` | `relays` |
| All | `name`, `tags` | `application`, `environment`, `name`, `tags` |
| All | `region`, `timeouts` | Not inputs: the Region of the provider, and the default times |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_ses_receipt_rule`, `_rule_set`, `_filter`, `aws_ses_active_receipt_rule_set` | SES API v1. See the [comparison](../sending#ses-api-v1-or-v2), also for when v1 is cheaper |
| `deliver_to_mailbox` | It delivers only to Amazon WorkMail, which is on the AWS sunset list and ends on March 31, 2027 |
| `deliver_to_q_business` | Niche: it feeds an index of Amazon Q Business |
| `smtp_password_wo` | A password as an input. The module takes a secret |
| `analysis` in conditions | Results of paid Add Ons, which need a subscription by hand |

#### What this module cannot set

The Terraform provider has no resource or argument for these (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Address lists | `aws mailmanager create-address-list`, then use its ARN in `allowed_recipients` or `rules` | For more than a few addresses |
| Add Ons against spam and viruses | SES console, **Email Add Ons**. Paid | Rules cannot use them here. Scan in the mail server behind a relay, or in a function |
| The action Reply | `aws mailmanager update-rule-set`. The next apply removes it | Use `lambda` |
| Archive of the mail that you send | `aws sesv2 put-configuration-set-archiving-options --archive-arn <archive_arn>` | Only when you must keep mails |

#### What Terraform does not show

- The mails in the archive, and mails that were refused or lost. Use `mail_logs` and `alarms`.
- If a secret has a value, and if it is right.

### Security & Compliance Guardrails

- **Refused unless allowed.** The default action is always `DENY`, and a public open endpoint never takes mail for every domain.
- **TLS 1.2 or newer by default.**
- **Passwords only as the ARN of a secret.** The plan stops on a private key in `ca_certificates`.
- **The role has only what the rules name**, and only the rule sets of this account and Region can use it.
- **SES does not check for viruses here.** Treat each stored file as dangerous.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. A deleted archive can be read no more and is gone after 30 days |
| Backup and recovery | The archive has no backup and AWS Backup does not support it. For a second copy add an `s3` action to a bucket with versions |
| KMS encryption | Your key by default, `aws_key` as a choice. No `off`: AWS always encrypts |
| Encryption in transit | TLS 1.2 or newer by default, `tls = "optional"` allows none. A relay always uses TLS |
| Logs | `mail_logs`, off by default, 3 days, with your key |
| Alarms and alerts | `alarms`, off by default. No `alerts`: AWS documents no event of Mail Manager on EventBridge |
| IAM | One role with only the rights of your rules. You can add policies and a boundary, or bring your own |
| Public access | **Public by nature:** a mail server must be reachable. `vpc_endpoint` makes it private |
| High availability | More than one zone, managed by AWS. A second Region is a second call |
| Secrets | Only ARNs |
| Cost | A fixed price for each month, see [Plans](#plans). The archive has a retention, 3 months by default. Give buckets a lifecycle rule |

#### Logs

Off by default. `mail_logs = { create = true }` turns all on, `types` chooses. The groups are
`/aws/vendedlogs/ses/<application>-<environment>-<name>/<type>`. They have mail addresses, which are personal data.

| Type | One line for |
| --- | --- |
| `messages` | Each accepted mail |
| `policy` | Each recipient, with the reason when it was refused. Turn it on before you create the MX record |
| `rules` | Each action, with its error |

The role that runs Terraform needs `ses:AllowVendedLogDeliveryForResource`.

#### Alarms

Off by default. An alarm fires above its threshold in 5 minutes.

| Key | Fires when | Default |
| --- | --- | --- |
| `failed_actions` | An action of a rule failed | `0` |
| `<label>_rejected` | The server of this relay refused a mail | `0` |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and Mail Manager was on none of the AWS lists for maintenance, sunset or shutdown.

## Usage Examples

### Minimal Working Example

The bucket and the key must exist. If the bucket uses a key of yours, add `encrypted_bucket`.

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

module "inbox" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/receiving?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "inbox"
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  allowed_recipients = ["@dev.example.com"]

  rules = [
    {
      name    = "store"
      actions = [{ s3 = { bucket_arn = "arn:aws:s3:::shop-dev-inbox" } }]
    },
  ]
}

output "dns_records" {
  description = "Create the MX record last. From then on mail arrives here."
  value       = module.inbox.dns_records
}
```

### Complete Production Example

A public endpoint for `inbox.example.com` with every input:

1. Forged mails get an answer and are dropped.
2. Every other mail goes to the archive for a year.
3. `orders@` goes to S3, SNS and a function, `info@` goes to the mailbox of `office@`.
4. Mail of your own people to `partner@` is sent on to an address outside.
5. All the rest goes to Google Workspace, or to your own server when its login is stored.

**Two steps:** apply, store the user name and password in the secret `shop-prod-inbox-relay-login`, then set
`relay_login_is_stored = true` and apply again. `inbox.example.com` must be verified before the first mail. The zone `example.com`, the
bucket, the function and both IAM policies must exist. All IDs are placeholders. In your own code create the MX record only after a test.

A `role` cannot be combined with `managed_policy_arns`, nor `vpc_endpoint` with `dual_stack`, nor `fips` with `tls = "optional"`.
`password_secret_arn` and `ca_certificates` belong to other types of `connection`:

```hcl
connection = {
  type                = "password"
  password_secret_arn = module.smtp_password.arn
}
```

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

variable "relay_login_is_stored" {
  description = "false on the first apply. Store the user name and password of the relay in its secret by hand, then set true and apply again."
  type        = bool
  default     = false
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  domain     = "inbox.example.com"
  name_arn   = "arn:aws:ses:${local.region}:${local.account_id}"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-inbox-events"
}

data "aws_route53_zone" "example" {
  name = "example.com"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inbox"

  key_policy_statements = {
    archive = {
      principals = { Service = ["ses.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
      conditions = [{ test = "Bool", variable = "aws:PrincipalIsAWSService", values = ["true"] }]
    }

    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/ses/shop-prod-inbox/*"]
      }]
    }
  }

  service_principals = {
    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "inbox_events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inbox-events"
  kms_key_arn = module.kms.arn

  policy_statements = {
    CloudWatchAlarms = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "relay_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inbox-relay-login"
  kms_key_arn = module.kms.arn

  policy_statements = {
    MailManagerReads = {
      actions    = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"]
      principals = [{ type = "Service", identifiers = ["ses.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["${local.name_arn}:mailmanager-smtp-relay/*"] },
      ]
    }
  }
}

module "domain" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/sending?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inbox"
  identity    = local.domain
}

module "inbox" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/receiving?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "inbox"
  tags                = { Team = "shop" }
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  allowed_recipients  = ["@${local.domain}"]
  allowed_sources     = ["0.0.0.0/0", "::/0"]
  blocked_sources     = ["198.51.100.0/24"]
  blocked_recipients  = ["old@${local.domain}"]
  max_message_size_mb = 25
  tls                 = "1.2"
  fips                = false
  enabled             = true

  connection = {
    type    = "open"
    ip_type = "dual_stack"
  }

  archive = {
    retention = "ONE_YEAR"
  }

  relays = merge(
    {
      workspace = { server = "aspmx.l.google.com" }
    },
    var.relay_login_is_stored ? {
      gateway = {
        server = "smtp.gateway.example.net"
        port   = 587
        login  = { secret_arn = module.relay_login.arn }
      }
    } : {},
  )

  rules = [
    {
      name       = "refuse-forged"
      conditions = [{ property = "SPF", values = ["FAIL"] }, { property = "DKIM", values = ["FAIL"] }]
      unless     = [{ property = "SOURCE_IP", values = ["192.0.2.0/24"] }]

      actions = [
        { bounce = { sender = "postmaster@${local.domain}", reason = "SPF and DKIM failed" } },
        { drop = true },
      ]
    },
    {
      name = "keep-everything"

      actions = [
        { add_header = { name = "X-Route", value = "shop-inbox" } },
        { archive = {}, on_failure = "drop" },
      ]
    },
    {
      name       = "orders"
      conditions = [{ property = "RECIPIENT", values = ["orders@${local.domain}"] }]

      actions = [
        {
          s3 = {
            bucket_arn       = "arn:aws:s3:::shop-prod-inbox"
            prefix           = "orders"
            encrypted_bucket = { kms_key_arn = module.kms.arn }
          }
          on_failure = "drop"
        },
        { sns = { topic_arn = module.inbox_events.arn, headers_only = true, encrypted_topic = { kms_key_arn = module.kms.arn } } },
        { lambda = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-orders-inbox" } },
        { drop = true },
      ]
    },
    {
      name       = "forward-info"
      conditions = [{ property = "RECIPIENT", operator = "STARTS_WITH", values = ["info@"] }]

      actions = [
        { replace_recipients = ["office@${local.domain}"] },
        { relay = { to = "workspace", keep_mail_from = true } },
        { drop = true },
      ]
    },
    {
      name = "own-mail-to-partner"

      conditions = [
        { property = "RECIPIENT", values = ["partner@${local.domain}"] },
        { property = "FROM", operator = "ENDS_WITH", values = ["@${local.domain}"] },
      ]

      actions = [
        { replace_recipients = ["orders@partner.example.org"] },
        { send = { identity_arns = [module.domain.arn], configuration_set_arns = [module.domain.configuration_set_arn] } },
        { drop = true },
      ]
    },
    {
      name    = "mailboxes"
      actions = [{ relay = { to = var.relay_login_is_stored ? "gateway" : "workspace", keep_mail_from = true }, on_failure = "continue" }]
    },
  ]

  role                     = null
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/email-extra"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  mail_logs = {
    create            = true
    types             = ["messages", "policy", "rules"]
    retention_in_days = 14
  }

  alarms = {
    create        = true
    sns_topic_arn = module.inbox_events.arn
    disabled      = []
    thresholds    = { failed_actions = 5 }
  }
}

resource "aws_route53_record" "domain" {
  for_each = module.domain.dns_records

  zone_id = data.aws_route53_zone.example.zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = each.value.ttl
  records = each.value.records
}

resource "aws_route53_record" "inbox" {
  for_each = module.inbox.dns_records

  zone_id = data.aws_route53_zone.example.zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = each.value.ttl
  records = each.value.records
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 63 characters | `string` | `**Required**` | Yes |
| `allowed_recipients` | `@domain`, address, ARN of an address list, or `*`, see [Who may send to whom](#who-may-send-to-whom) | `set(string)` | `**Required**` | Yes |
| `rules` | List of `{ name, conditions = [], unless = [], actions }`, see [Rules](#rules) | `list(object({...}))` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. **A change replaces the archive** | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `allowed_sources` | IPv4 and IPv6 ranges that may send. Empty: all | `set(string)` | `[]` | No |
| `blocked_sources` | IPv4 and IPv6 ranges that may never send | `set(string)` | `[]` | No |
| `blocked_recipients` | Addresses and `@domains` that get no mail | `set(string)` | `[]` | No |
| `max_message_size_mb` | 1 to 40 | `number` | `null` | No |
| `connection` | `{ type = "open", password_secret_arn, ca_certificates, revocation_lists, vpc_endpoint = { id }, ip_type = "ipv4" }`, see [How servers connect](#how-servers-connect) | `object({...})` | `{}` | No |
| `tls` | `1.2`, `1.3` or `optional` | `string` | `"1.2"` | No |
| `fips` | FIPS modules, only in the US and Canada | `bool` | `false` | No |
| `enabled` | `false` refuses all mail. The price stays | `bool` | `true` | No |
| `relays` | Label to `{ server, port = 25, login = { secret_arn } }` | `map(object({...}))` | `{}` | No |
| `archive` | `{ retention = "THREE_MONTHS" }`. **Paid by size** | `object({...})` | `null` | No |
| `role` | `{ arn }` of an own role | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Boundary for the role of the module | `string` | `null` | No |
| `mail_logs` | `{ create = false, types = ["messages", "policy", "rules"], retention_in_days = 3 }`, see [Logs](#logs) | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the endpoint, and the SMTP user name with a password | No |
| `arn` | ARN of the endpoint, for the policy of a secret or key | No |
| `hostname` | SMTP server name. `null` with a `vpc_endpoint` | No |
| `dns_records` | Key `mx_<domain with _>` to `{ name, type, ttl, records }`, for `aws_route53_record`. Only for a public open endpoint | No |
| `archive_arn` | ARN of the archive, for mail that you send. `null` without `archive` | No |
| `role_arn` | ARN of the role, for the policy of a bucket or key in another account. `null` when the module makes none | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `connection.type`, `vpc_endpoint`, `ip_type` | **A new endpoint with a new host name and user name.** Change the MX record |
| `fips` for a public `password` or for `certificate` | AWS cannot change it. Replace the endpoint with `terraform apply -replace` |
| `encryption`, `kms_key_arn` | **A new, empty archive.** The rules move to it first, then the old one is deleted: you cannot search it any more, and its mails are gone after 30 days |
| `archive` removed | **All archived mails are lost** after 30 days |
| `archive.retention` | In place, once a week at most |
| `application`, `environment`, `name` | Endpoint, policy, rules and relays are renamed. Role and logs are replaced |
| Everything else | In place |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| The apply of the endpoint fails with a secret | The secret is empty, uses the AWS key, or its policy does not allow SES | [Secrets](#secrets) |
| Senders get "rejected" | Recipient, source or TLS is not allowed | `mail_logs` with `policy` |
| Mail arrives, but nothing is stored | No rule matched, or an action failed | `mail_logs` with `rules`, and `failed_actions` |
| A relay fails before it sends | The recipient's domain is not verified, and the relay has no `login` | Verify it with `ses/sending` |
| `send` fails | The From address is not one of your identities, its configuration set is missing in `configuration_set_arns`, or the account is in the sandbox | [Rules](#rules), [`ses/sending`](../sending#leave-the-sandbox) |
| The archive stays empty, but the rule reports success | The key policy has a condition that SES does not send | [Key policy](#key-policy) |
| The new archive fails with a conflict | You went back to an archive or key that you had in the last 30 days, and the old archive still waits for its deletion. Not confirmed | Wait, or use another key or `name` |

#### Quotas

10 open endpoints, 50 with a password and 10 with certificates in a Region, 40 rule sets, 40 rules in a set, 10 actions in a rule, 10
`relay` and `send` actions in a set, 20 statements in the traffic policy, 40 relays, 10 archives, 100 recipients and 40 MB for a mail. AWS
raises none of these. See [the quotas](https://docs.aws.amazon.com/ses/latest/dg/quotas.html).

#### Sandbox test

`tests/sandbox` creates two open endpoints, three archives, changes the key of one, a role, logs and an alarm, and removes them. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **It costs a small part of the monthly price of two endpoints.** It receives no mail.
- The archives stay for 30 days until AWS deletes them, and the KMS key for 7 days.
- It does not test a password, a certificate, a VPC endpoint or a relay.

## AWS References

- Mail Manager: https://docs.aws.amazon.com/ses/latest/dg/eb.html
- Endpoints: https://docs.aws.amazon.com/ses/latest/dg/eb-ingress.html
- Traffic policies: https://docs.aws.amazon.com/ses/latest/dg/eb-filters.html
- Conditions: https://docs.aws.amazon.com/ses/latest/dg/eb-rules-conditions.html
- Actions: https://docs.aws.amazon.com/ses/latest/dg/eb-rules-actions.html
- Relays: https://docs.aws.amazon.com/ses/latest/dg/eb-relay.html
- Archive: https://docs.aws.amazon.com/ses/latest/dg/eb-archiving.html
- Policies for roles, secrets and keys: https://docs.aws.amazon.com/ses/latest/dg/eb-policies.html
- Encryption: https://docs.aws.amazon.com/ses/latest/dg/encryption-rest.html
- Logs: https://docs.aws.amazon.com/ses/latest/dg/eb-logging.html
- Metrics: https://docs.aws.amazon.com/ses/latest/dg/eb-rules-monitoring.html
- API: https://docs.aws.amazon.com/sesmailmanager/latest/APIReference/Welcome.html
- WorkMail and other services that end: https://docs.aws.amazon.com/general/latest/gr/sunset_services.html
