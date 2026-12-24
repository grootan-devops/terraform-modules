# AWS Cognito Module

Creates a user pool in Amazon Cognito: the sign-in for the users of **your own app**. It can also sign them in through Google, Apple,
a company login and more, protect your APIs with tokens, and give users temporary AWS credentials.

With only the required inputs you get an empty user pool on the free plan. Users sign in with their email address, a password and an
authenticator app. Only an administrator can create users, and AWS refuses to delete the pool.

It is not for the people who work in your AWS accounts: that is [`security/iam/identity-center`](../iam/identity-center).

### Architecture & Managed Resources

```mermaid
flowchart LR
  providers[identity_providers] --> idp[Google, Apple, OIDC, SAML] --> pool[aws_cognito_user_pool.this]
  secrets[security/secrets-manager] -->|client_secret.arn| idp
  apis[apis] --> server[aws_cognito_resource_server.this] --> pool
  pool --> client[Clients, with and without a secret]
  client --> page[aws_cognito_managed_login_branding.this]
  domain[domain] --> page
  groups[groups, users] --> pool
  triggers[lambda_triggers] --> pool
  client --> identity["aws_cognito_identity_pool.this[0]"] --> roles[aws_iam_role.this]
  kms[security/kms] -->|kms_key_arn| logs[Log groups]
  pool --> logs
  pool -->|arn| waf[network/waf, network/load-balancer]
  pool -->|issuer_url, client_ids| api[integration/api-gateway/http]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cognito_user_pool.this` | Always | `plan`, `sign_in`, `password_policy`, `email`, `messages`, `self_sign_up`, `deletion_protection`, attributes |
| `aws_lambda_permission.trigger["<trigger>"]` | One per trigger | `lambda_triggers` |
| `aws_cognito_identity_provider.saml["<label>"]` | One per `saml` provider | `identity_providers` |
| `aws_cloudformation_stack.identity_provider["<label>"]` | One per other provider | `identity_providers` |
| `aws_cognito_resource_server.this["<label>"]` | One per API | `apis` |
| `aws_cognito_user_pool_client.this["<label>"]` | One per client without a secret | `clients` |
| `aws_cloudformation_stack.client["<label>"]`, `terraform_data.secret_client_id["<label>"]` | One per client with a secret | `clients` |
| `aws_cognito_managed_user_pool_client.this["<label>"]` | One per entry. Taken over, not created | `aws_service_clients` |
| `aws_cognito_user_pool_domain.this["prefix"]`, `["custom"]` | When set | `domain` |
| `aws_cognito_managed_login_branding.this["<label>"]` | With `domain`, one per client with `callback_urls` | `clients[*].branding` |
| `aws_cognito_user_group.this`, `aws_cognito_user.this`, `aws_cognito_user_in_group.this` | One per entry | `groups`, `users` |
| `aws_cognito_risk_configuration.this[0]` | With `threat_protection` | `threat_protection` |
| `aws_cognito_identity_pool.this[0]` and its roles attachment | With `identity_pool` | `identity_pool` |
| `aws_cognito_identity_pool_provider_principal_tag.this[0]` | With `principal_tags` | `identity_pool.principal_tags` |
| `aws_iam_role.this["signed-in"]`, `["guest"]`, `["group-<name>"]` and policies | With `identity_pool` | `identity_pool`, `groups[*].role` |
| `aws_cognito_log_delivery_configuration.this[0]`, `module.log_group` | With `user_pool_logs.create` | `user_pool_logs` |
| `module.alarms`, `aws_cloudwatch_event_rule.alert` | When set | `alarms`, `alerts` |

Clients wait for providers and APIs, and users for the permission of the triggers, because AWS checks or calls them at once.

#### Plans

`plan` is always sent to AWS. An input that needs `plus` stops the plan on `essentials`; nothing turns the paid plan on by itself.

| Feature | Input | `essentials` (default) | `plus` |
| --- | --- | --- | --- |
| Free users each month | | The first 10,000 | **None** |
| Free users through SAML and OIDC each month | | The first 50 | The first 50 |
| Passkeys, codes by email, sign-in page, password history | `sign_in`, `domain`, `password_policy` | Yes | Yes |
| Undo changes to users (point-in-time recovery) | AWS does it by itself | 1 day | 14 days |
| Stolen passwords, risky sign-ins, IP ranges | `threat_protection` | Fails at plan | Yes |
| Log of each sign-in | `user_pool_logs.types` with `sign_ins` | Fails at plan | Yes |
| The real IP address of the user from your server | `clients[*].accept_ip_address_of_the_app` | Fails at plan | Yes |

- Both are billed by active users. The free amount is for the whole account or organization, and does not exist in GovCloud. Tokens
  for `machine` clients cost extra on both. See [prices](https://aws.amazon.com/cognito/pricing/).
- **Up:** set `plan = "plus"`. It costs money at once, also without `threat_protection`.
- **Down:** remove `plan` and the three inputs in one change. Users stay. The risk history ends and recovery is back to 1 day.
- **`lite` is not offered.** It has the same free amount, but only the old sign-in page, and no passkeys, recovery or password history.

#### Choosing inputs

| You need | Use |
| --- | --- |
| A website or mobile app with the ready sign-in page | `clients` with `callback_urls`, and `domain` |
| Your own sign-in form | `clients` without `callback_urls`, and the SDK |
| A program that calls your API without a person | `apis`, and a client with `type = "machine"` |
| Sign-in with Google, Apple, Facebook, Amazon | `identity_providers` with `google`, `apple`, `facebook`, `amazon` |
| Sign-in with a company login such as Entra ID or Okta | `identity_providers` with `saml` or `oidc` |
| More than a few emails a day, or codes by email | `email` |
| Users that upload to S3 from the browser | `identity_pool` |
| A firewall in front of it | `association_arns` of `network/waf` with the output `arn` |

#### Clients

| Field | Meaning | Default |
| --- | --- | --- |
| `type` | `user`: people sign in. `machine`: a program, needs `secret` and `scopes` of `apis` | `"user"` |
| `secret` | A secret, for apps on a server only. **A change makes a new client ID** | `false` |
| `callback_urls`, `logout_urls` | Where the page sends people. `http://` only for localhost | `[]` |
| `scopes` | What the token may do. `<identifier>/<scope>` for `apis` | `openid`, `email`, `profile` |
| `cognito_users`, `identity_providers` | Who may sign in: users of this pool, and labels of `identity_providers` | `true`, `[]` |
| `auth_flows` | For your own form with the SDK | `ALLOW_USER_AUTH`, `ALLOW_USER_SRP_AUTH` |
| `access_token_minutes`, `id_token_minutes` | 5 to 1440 | `60` |
| `refresh_token_days` | 1 to 3650 | `30` |
| `rotate_refresh_token`, `rotation_grace_seconds` | A new refresh token each time. The old one works 0 to 60 seconds more | `true`, `10` |
| `sign_in_minutes` | Time to finish a sign-in, 3 to 15 | `3` |
| `read_attributes`, `write_attributes` | What the app may read and change. `null` is all | `null` |
| `accept_ip_address_of_the_app` | Needs `secret` and `plus` | `false` |
| `branding` | Look of the page: `settings_json` from the editor in the console, and `images` | AWS look |

- With `rotate_refresh_token`, the app must renew with `GetTokensFromRefreshToken` or the token endpoint, not `REFRESH_TOKEN_AUTH`.
- **`write_attributes = null` lets users change every mutable attribute.** Limit it before you trust one, such as a customer number.
- Some flows are not offered for security, see [Login flows](#login-flows).

#### Login flows

Front channel: the browser of the user carries the step. Back channel: the app or server calls Cognito directly.

| Flow | Channel | How to turn it on |
| --- | --- | --- |
| Authorization code, with PKCE | Front for the sign-in, back for the tokens | `callback_urls`, and `domain`. The only flow of the sign-in page |
| Google, Apple, Facebook, Amazon, OIDC, SAML | Same as above | `identity_providers`, also in the client |
| Client credentials | Back | `type = "machine"`, `secret = true`, `scopes`, and `domain` |
| Refresh token | Back | Always on for `user` clients |
| Password, protected (SRP) | Back | `ALLOW_USER_SRP_AUTH`, on by default |
| Choice: password, code by email or passkey | Back | `ALLOW_USER_AUTH`, on by default. Codes and passkeys also need `sign_in.first_factors` |
| Your own challenge with Lambda | Back | `ALLOW_CUSTOM_AUTH`, and the three challenge triggers |

| App | Code with PKCE | SRP | Code by email | Passkey | Own challenge | Client credentials |
| --- | --- | --- | --- | --- | --- | --- |
| Website or mobile app, with the sign-in page | Yes | No | Yes, on the page | Yes, on the page | No | No |
| Website or mobile app, with your own form | No | Yes | Yes | Yes | Yes | No |
| Web app on a server (`secret = true`) | Yes | Yes | Yes | Yes | Yes | No |
| Program without a person (`machine`) | No | No | No | No | No | Yes |
| TV or device without a keyboard | No | No | No | No | You build it | No |

**Never use these flows.** They are a security risk, so the module has no input for them, and the plan stops on their names:

| Flow | Risk | Use instead |
| --- | --- | --- |
| `implicit` | Tokens are in the address of the page, and leak through the history and logs. AWS calls it legacy | Authorization code with PKCE |
| `ALLOW_USER_PASSWORD_AUTH` | The app sends the plain password. A bad app or its logs can leak it | `ALLOW_USER_SRP_AUTH`, or a passkey |
| `ALLOW_ADMIN_USER_PASSWORD_AUTH` | Your server sees the plain password of each user | The same |
| `ADMIN_NO_SRP_AUTH`, `CUSTOM_AUTH_FLOW_ONLY`, `USER_PASSWORD_AUTH` | Legacy names of flows like these | The same |
| Classic flow of the identity pool | The app chooses its AWS role itself | The enhanced flow, always on |

- Do not turn them on by hand in the console either. Terraform turns them off again for clients without a secret.
- **`ALLOW_USER_AUTH` still takes a plain password when the app asks for the challenge `PASSWORD`.** Use `PASSWORD_SRP`, a code or a passkey in
  your own form. For SRP only, set `auth_flows = ["ALLOW_USER_SRP_AUTH"]`; codes and passkeys then do not work.
- Only two features need that plain password: the trigger `user_migration`, while users move, and the check for stolen passwords at
  sign-in. Both work with `ALLOW_USER_AUTH` and on the sign-in page.
- **PKCE is the job of the app.** Cognito supports it, but has no setting that makes it required.
- **Codes by email need `email`, and MFA `optional` or `off`.** Passkeys need the same MFA setting.
- **TV login** (device code, RFC 8628) and **back-channel logout** are not in the AWS docs of Cognito (checked on 2026-12-24). SAML has a
  front-channel sign-out: `saml.sign_out`.
- Token exchange (RFC 8693) exists in AWS. This module does not offer it yet.

#### Secrets

No secret is in the Terraform code, plan or state.

| Secret | Where it is |
| --- | --- |
| Of Google, Okta and others | In your secret, from `security/secrets-manager`: JSON such as `{"client_secret":"..."}`. CloudFormation reads it at apply |
| Of a client with `secret = true` | In Cognito. `network/load-balancer` reads it by itself. For your own app, copy it once into your own secret |
| Temporary passwords of `users` | Only in the email that Cognito sends |

- That is why these two are CloudFormation stacks: `aws_cognito_identity_provider` and `aws_cognito_user_pool_client` would save the
  secret in the state. Terraform needs `cloudformation:*Stack*`, and `secretsmanager:GetSecretValue` on the secret.
- **A new value in your secret:** set the new `version_id`. Without `version_id`, AWS reads the secret only when something else changes.
- Copy the secret of a client with `aws cognito-idp describe-user-pool-client --user-pool-id <id> --client-id <id>`.

#### Sign in through others

- Give the other side this address: `https://<domain>/oauth2/idpresponse`, or for SAML `https://<domain>/saml2/idpresponse` and the
  entity ID `urn:amazon:cognito:sp:<id>`. So it needs `domain`.
- `attribute_mapping` must fill all `required_attributes`, and each client needs them in `write_attributes`.
- MFA of Cognito does not apply to these users. It is the job of the other side.

#### Domain

- `prefix` works at once. `custom` needs a certificate in `us-east-1` for the name, and an **A record on the parent**, such as
  `shop.example.com` for `auth.shop.example.com`, or the apply fails.
- Then create an alias record with `custom_domain_target`. A new domain needs up to one hour.

#### AWS credentials for users

- Each user gets `signed_in_role`, or the role of the first group (lowest `precedence`) with a `role`. New roles have no rights.
- The module makes the roles itself, because their trust needs the ID of the identity pool and the pool needs their ARN.
  `security/iam/role` does not support this trust.
- `principal_tags` come from claims of the token. Never use an attribute that the user can change.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Nothing to set up. Any app or API can check the tokens with `issuer_url` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The users are not shared |
| Copy it to other Regions | AWS can (Multi-Region replication), the provider cannot. See [below](#what-this-module-cannot-set) |

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| `required_attributes`, a changed or removed custom attribute | Not possible. The apply fails, or Terraform plans a **new pool without users**. Read the plan |
| `secret` or `type` of a client | New client with a new ID |
| Label of a client, group, provider or user | Removed and created again |
| `email` of a user | New user |
| `application`, `environment`, `name` | The pool gets a new name and stays. Roles, log groups and secret clients are new |

#### Move from 3.1.0

The pool stays when its name stays. **The plan must not destroy or replace `aws_cognito_user_pool.this`.**

- Set `domain`, `clients`, `groups` and `sign_in` as before; the names of the fields are new. MFA and first factors must match, or users
  notice it.
- Clients with a secret get a new ID and secret.
- The sign-in page changes from the old one to managed login.
- Roles for the identity pool are now made here. `user_pool_id`, `user_pool_arn` and `user_pool_endpoint` are now `id`, `arn` and `issuer_url`.

#### Argument coverage

Every resource of Cognito in `hashicorp/aws` v6.75.0.

| Resource | Input |
| --- | --- |
| `aws_cognito_user_pool` | All of `sign_in`, `password_policy`, `email`, `messages`, attributes, `lambda_triggers`, `threat_protection` |
| `aws_cognito_user_pool_client` | `clients` |
| `aws_cognito_managed_user_pool_client` | `aws_service_clients` |
| `aws_cognito_identity_provider` | `identity_providers` |
| `aws_cognito_resource_server` | `apis` |
| `aws_cognito_user_pool_domain`, `aws_cognito_managed_login_branding` | `domain`, `clients[*].branding` |
| `aws_cognito_user_group`, `aws_cognito_user`, `aws_cognito_user_in_group` | `groups`, `users` |
| `aws_cognito_risk_configuration` | `threat_protection`, for the whole pool |
| `aws_cognito_log_delivery_configuration` | `user_pool_logs` |
| `aws_cognito_identity_pool`, `_roles_attachment`, `_provider_principal_tag` | `identity_pool`, `groups[*].role` |
| `aws_cognito_user_pool_ui_customization` | Not used, see [Not covered](#not-covered) |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_cognito_user_pool_ui_customization` | Only for the old sign-in page (hosted UI, classic). `clients[*].branding` replaces it |
| `analytics_configuration` of a client | AWS ended Amazon Pinpoint on 2026-10-30. It has no effect |
| `implicit`, plain password flows, legacy flow names, classic flow of the identity pool | Security risk, see [Login flows](#login-flows) |
| `pre_token_generation` with `V1_0` | Older. It changes only ID tokens |
| SMS: `sms_configuration`, `custom_sms_sender`, phone numbers for sign-in | The provider has only the older way through SNS, and AWS cannot remove it from a pool. See below |
| `password` and `temporary_password` of a user | They would be in the state |
| Sign-in with a free user name (`alias_attributes`) | Email is simpler, and cannot be changed later |
| Verification by link | A code also works in your own form |
| `threat_protection` for one client | One setting for all is simpler |
| Other providers directly in the identity pool | Connect them to the user pool |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| **Your own KMS key for the users** (`KeyConfiguration`) | AWS CLI, `update-user-pool` | Wait. AWS sets everything that an update leaves out back to its default, so the next change by Terraform can undo it |
| Copy in another Region | Console, `create-user-pool-replica` | Needs your own key first. Wait |
| Passkeys together with required MFA (`WebAuthnFactorConfiguration`) | Same as the key | Wait, or use `mfa = "optional"` |
| SMS through AWS End User Messaging (`EumsSms`) | Same as the key | Use email or an authenticator app |
| TLS 1.3 only on your own domain (`SecurityPolicy`) | `update-user-pool-domain` | AWS needs at least TLS 1.2 with this page |
| Secret of a client in Secrets Manager, changed by AWS (`PublishSecretsInAWSSecretsManager`) | Possible in the stack, left out | A module never lets AWS create a secret (module standard, file 08) |
| Registration of clients by apps and AI agents, sign-in levels (ACR), limit of sessions | Console | |

#### What Terraform does not show

- Users that sign up or that an administrator adds, and their groups.
- Changes made by hand to the CloudFormation stacks: use "Detect drift" there.
- Changes in the branding editor of the console are undone by the next apply.

### Security & Compliance Guardrails

- **Nobody registers alone** unless you set `self_sign_up`.
- **MFA is required**, with an authenticator app.
- **An app cannot find out who has an account:** Cognito gives the same answer for unknown users.
- **Only the code flow**, tokens can be revoked, and refresh tokens change with each use.
- **Triggers** can be called only by this pool, and roles only by users of this identity pool.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | On by default (`deletion_protection`). Set `false` and apply before a destroy |
| Backup and recovery | AWS can undo changes to users for 1 day, or 14 with `plus`. Always on, started in the console. It does not bring back a deleted pool. AWS Backup does not support Cognito |
| KMS encryption | Users: always encrypted with a key of AWS, see [above](#what-this-module-cannot-set). Log groups and codes for `custom_email_sender`: your key |
| Encryption in transit | Only HTTPS, at least TLS 1.2 on your own domain |
| Logs | `user_pool_logs`, off by default, 3 days. CloudTrail records the calls |
| Alarms and alerts | Both, off by default |
| IAM | Roles only with `identity_pool`, without rights by default. Each takes more policies and a boundary |
| Public access | The sign-in address is public by nature. `self_sign_up` and `guest_role` are off |
| High availability | More than one zone, managed by AWS |
| Secrets | Only the ARN of your secret. None in the state, none created in Secrets Manager |
| Cost | Free for the first 10,000 users on `essentials`. Logs end after 3 days |

#### Key policy

| Who | Needs on the key | When |
| --- | --- | --- |
| `logs.<region>.amazonaws.com` | As in the [complete example](#complete-production-example) | `user_pool_logs` |
| The role that runs Terraform | `kms:DescribeKey`, and `kms:CreateGrant` for the trigger | Always, `custom_email_sender` |
| The role of your email function | `kms:Decrypt` | `custom_email_sender` |

#### Email

Without `email`, Cognito sends only a few emails a day: good for tests. For your own sender, the SES identity must be verified and
SES out of the sandbox. The identity needs no policy: AWS makes a service-linked role, so the role that runs Terraform needs
`iam:CreateServiceLinkedRole`, also for logs. Make the identity with `integration/ses/sending`, and pass its `arn` and `configuration_set_name`.
**Some Regions have no SES of their own for Cognito**, see [the list](https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-email.html). There the identity
is in another Region and needs a policy: `cognito_user_pools` of `integration/ses/sending`.

With MFA by email, a user cannot also reset the password by email. Offer `authenticator_app` too, or an administrator must reset it.

#### Alarms and alerts

| Alarm | Fires when, in 5 minutes | Threshold |
| --- | --- | --- |
| `sign_in_throttles`, `sign_up_throttles`, `token_refresh_throttles` | AWS refused requests | 1 |
| `federation_throttles` | The same through another provider. Needs `identity_providers` | 1 |
| `stolen_passwords` | A leaked password was used. Needs `threat_protection` | 1 |
| `account_takeover` | Risky sign-ins. Needs `threat_protection` | 10 |
| `sign_ups` | More new accounts than you expect | Yours, or no alarm |
| `sign_in_success_percent` | Fewer sign-ins succeed than you expect | Yours, or no alarm |

| Alert | When |
| --- | --- |
| `deleted` | Somebody deleted the pool |
| `settings_changed` | Pool, MFA, risk settings, logs or domain changed, also by Terraform |
| `providers_changed`, `clients_changed` | A provider or client was added, changed or removed |

Alerts need a CloudTrail trail (`security/cloudtrail`). That the pool ID is always in `requestParameters.userPoolId` is not confirmed.

#### What can fail

| Problem | What to do |
| --- | --- |
| The prefix of `domain` is taken | Choose another. It is shared by all customers in the Region |
| The apply refuses your own domain | Create an A record on the parent |
| The sign-in page is not available | The client has no look. Check that it has `callback_urls` and that `domain` is set here |
| Sign-in through Google fails after a new secret | Set the new `version_id` |
| Limits: 1,000 clients, 300 providers, 100 APIs, 20 looks of the page | [Quotas](https://docs.aws.amazon.com/cognito/latest/developerguide/quotas.html). The first three can be raised |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Written for Terraform 1.17.3 and provider 6.75.0. On 2026-12-24 none of the arguments in use was deprecated in the provider, and Cognito
user pools and identity pools were not on the lists of retired AWS services.

## Usage Examples

### Minimal Working Example

```hcl
module "login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "login"

  clients = {
    web = {}
  }
}
```

### Complete Production Example

1. `login` uses every input except `aws_service_clients`, on the paid plan. `web` is a website, `admin` an app behind a load balancer with
   the company login, `nightly-export` a program.
2. `search_login` is for OpenSearch Dashboards, on the free plan. **Two steps:** apply without `aws_service_clients`, create the OpenSearch
   domain, then add it.

The secrets, Lambda functions, SES identity, certificate and policies must exist first. All IDs are placeholders.

These cannot be combined: required MFA with `email_otp` or `passkey`, and `kms_key_arn` with `encryption = "aws_key"`.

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

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-login-alerts"
  secrets    = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret"
  functions  = "arn:aws:lambda:${local.region}:${local.account_id}:function"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "login"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/cognito/shop-prod-login/*"]
      }]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "login-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "login"
  tags                = { Team = "platform" }
  plan                = "plus"
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  deletion_protection = true
  self_sign_up        = true

  sign_in = {
    first_factors    = ["password", "email_otp", "passkey"]
    mfa              = "optional"
    mfa_methods      = ["authenticator_app", "email"]
    remember_devices = "ask"
    passkey          = { domain = "auth.shop.example.com", user_verification = "required" }
  }

  password_policy = {
    minimum_length          = 14
    require_lowercase       = true
    require_uppercase       = true
    require_numbers         = true
    require_symbols         = true
    history_size            = 10
    temporary_password_days = 3
  }

  email = {
    ses_identity_arn  = "arn:aws:ses:${local.region}:${local.account_id}:identity/shop.example.com"
    from              = "Shop <login@shop.example.com>"
    reply_to          = "help@shop.example.com"
    configuration_set = "shop-login"
  }

  messages = {
    invitation   = { subject = "Welcome to Shop", text = "Your user name is {username} and your temporary password is {####}" }
    verification = { subject = "Your Shop code", text = "Your code is {####}" }
    sign_in      = { subject = "Your Shop sign-in code", text = "Your sign-in code is {####}" }
  }

  required_attributes = ["given_name"]

  custom_attributes = {
    customer_number = { type = "Number", mutable = false, min = 1 }
    department      = { min = 1, max = 64 }
  }

  lambda_triggers = {
    custom_email_sender  = { lambda_arn = "${local.functions}:shop-prod-login-email" }
    pre_sign_up          = { lambda_arn = "${local.functions}:shop-prod-login-check-sign-up:live" }
    pre_token_generation = { lambda_arn = "${local.functions}:shop-prod-login-tokens", event_version = "V3_0" }
  }

  identity_providers = {
    google = {
      type          = "google"
      client_id     = "1234567890-example.apps.googleusercontent.com"
      client_secret = { arn = "${local.secrets}:shop-prod-google-login-AbCdEf" }

      attribute_mapping = {
        email      = "email"
        given_name = "given_name"
      }
    }

    apple = {
      type          = "apple"
      client_id     = "com.example.shop"
      client_secret = { arn = "${local.secrets}:shop-prod-apple-login-AbCdEf", json_key = "private_key" }
      apple         = { team_id = "A1B2C3D4E5", key_id = "F6G7H8J9K0" }

      attribute_mapping = {
        email      = "email"
        given_name = "firstName"
      }
    }

    partner-okta = {
      type          = "oidc"
      client_id     = "0oa1example"
      scopes        = ["openid", "email", "profile"]
      email_domains = ["partner.example.org"]
      oidc          = { issuer = "https://partner.okta.com", request_method = "GET" }

      client_secret = {
        arn        = "${local.secrets}:shop-prod-partner-login-AbCdEf"
        json_key   = "client_secret"
        version_id = "11111111-1111-4111-8111-111111111111"
      }

      attribute_mapping = {
        email      = "email"
        given_name = "given_name"
      }
    }

    staff = {
      type          = "saml"
      email_domains = ["shop.example.com"]

      saml = {
        metadata_url       = "https://login.microsoftonline.com/11111111-1111-4111-8111-111111111111/federationmetadata/2007-06/federationmetadata.xml"
        sign_requests      = true
        encrypted_answers  = true
        sign_out           = true
        start_from_company = false
      }

      attribute_mapping = {
        email      = "http://schemas.xmlsoap.org/ws/2005/05/identity/claims/emailaddress"
        given_name = "http://schemas.xmlsoap.org/ws/2005/05/identity/claims/givenname"
      }
    }
  }

  apis = {
    orders = {
      identifier = "https://orders.shop.example.com"

      scopes = {
        read  = "Read orders"
        write = "Create and change orders"
      }
    }
  }

  clients = {
    web = {
      callback_urls          = ["https://shop.example.com/callback", "http://localhost:3000/callback"]
      logout_urls            = ["https://shop.example.com"]
      scopes                 = ["openid", "email", "profile", "https://orders.shop.example.com/read"]
      identity_providers     = ["google", "apple", "partner-okta"]
      access_token_minutes   = 15
      id_token_minutes       = 15
      refresh_token_days     = 7
      rotation_grace_seconds = 30
      sign_in_minutes        = 5
      read_attributes        = ["email", "email_verified", "given_name", "custom:customer_number"]
      write_attributes       = ["email", "given_name"]

      branding = {
        settings_json = jsonencode({ categories = { global = { colorSchemeMode = "LIGHT" } } })
        images = {
          logo = {
            category   = "FORM_LOGO"
            color_mode = "LIGHT"
            extension  = "SVG"
            base64     = base64encode("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\"/>")
          }
        }
      }
    }

    admin = {
      secret                       = true
      callback_urls                = ["https://admin.shop.example.com/oauth2/idpresponse"]
      cognito_users                = false
      identity_providers           = ["staff"]
      auth_flows                   = ["ALLOW_USER_AUTH"]
      rotate_refresh_token         = false
      accept_ip_address_of_the_app = true
    }

    nightly-export = {
      type   = "machine"
      secret = true
      scopes = ["https://orders.shop.example.com/read"]
    }
  }

  domain = {
    prefix = "shop-prod-login"
    custom = {
      name            = "auth.shop.example.com"
      certificate_arn = "arn:aws:acm:us-east-1:${local.account_id}:certificate/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    }
  }

  groups = {
    customers = { description = "Everybody who buys", precedence = 20 }

    support = {
      description = "Reads the files of customers"
      precedence  = 10

      role = {
        managed_policy_arns = ["arn:aws:iam::${local.account_id}:policy/shop-prod-read-tickets"]

        inline_policies = {
          read-customer-files = jsonencode({
            Version   = "2012-10-17"
            Statement = [{ Effect = "Allow", Action = "s3:GetObject", Resource = "arn:aws:s3:::shop-prod-customer-files/*" }]
          })
        }
      }
    }
  }

  users = {
    first-admin = {
      email      = "jane@shop.example.com"
      groups     = ["support"]
      attributes = { given_name = "Jane", "custom:customer_number" = "1" }
      enabled    = true
    }
  }

  threat_protection = {
    mode                   = "enforced"
    custom_auth_mode       = "audit"
    block_stolen_passwords = true
    low_risk               = "allow"
    medium_risk            = "mfa_if_set_up"
    high_risk              = "block"
    notify_users           = true
    blocked_ip_ranges      = ["198.51.100.0/24"]
    trusted_ip_ranges      = ["192.0.2.0/24"]
  }

  identity_pool = {
    clients        = ["web"]
    principal_tags = { customer = "sub" }

    signed_in_role = {
      permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/app-boundary"

      inline_policies = {
        own-files = jsonencode({
          Version   = "2012-10-17"
          Statement = [{ Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject"], Resource = "arn:aws:s3:::shop-prod-customer-files/$${aws:PrincipalTag/customer}/*" }]
        })
      }
    }

    guest_role = {
      inline_policies = {
        send-events = jsonencode({
          Version   = "2012-10-17"
          Statement = [{ Effect = "Allow", Action = "rum:PutRumEvents", Resource = "arn:aws:rum:${local.region}:${local.account_id}:appmonitor/shop-prod-web" }]
        })
      }
    }
  }

  user_pool_logs = {
    create            = true
    types             = ["message_errors", "sign_ins"]
    retention_in_days = 14
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["token_refresh_throttles"]

    thresholds = {
      account_takeover        = 25
      sign_in_success_percent = 50
      sign_ups                = 200
    }
  }

  alerts = {
    changes = {
      sns_topic_arn = module.alerts.arn
      events        = ["deleted", "settings_changed", "providers_changed", "clients_changed"]
      enabled       = true
    }
  }
}

module "search_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search-login"
  domain      = { prefix = "shop-prod-search" }

  clients = {
    placeholder = {}
  }

  identity_pool = {
    clients = ["placeholder"]
  }

  aws_service_clients = {
    dashboards = {
      name_prefix          = "AmazonOpenSearchService-shop-prod-search"
      access_token_minutes = 30
      id_token_minutes     = 30
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-`, starting with a letter | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 60 characters | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `plan` | `essentials`, or the paid `plus`. See [Plans](#plans) | `string` | `"essentials"` | No |
| `encryption` | Key of the log groups: `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your symmetric key. Needed for logs with `customer_key`, and for the trigger `custom_email_sender` | `string` | `null` | No |
| `deletion_protection` | AWS refuses to delete the pool while this is `true` | `bool` | `true` | No |
| `self_sign_up` | `true` lets anybody register. **Public** | `bool` | `false` | No |
| `sign_in` | `first_factors` (`password`, `email_otp`, `passkey`), `mfa` (`required`, `optional`, `off`), `mfa_methods` (`authenticator_app`, `email`), `remember_devices` (`off`, `ask`, `always`), `passkey` (`domain`, `user_verification`) | `object({...})` | `{}` | No |
| `password_policy` | `minimum_length` 12, `require_lowercase`, `require_uppercase`, `require_numbers`, `require_symbols` all `true`, `history_size` 5, `temporary_password_days` 7 | `object({...})` | `{}` | No |
| `email` | Your SES identity as the sender: `ses_identity_arn`, `from`, `reply_to`, `configuration_set` | `object({...})` | `null` | No |
| `messages` | `subject` and `text` of `invitation`, `verification` and `sign_in` | `object({...})` | `{}` | No |
| `required_attributes` | Standard attributes that every user needs, next to email. **Cannot be changed later** | `set(string)` | `[]` | No |
| `custom_attributes` | Name to `type`, `mutable`, `min`, `max`. You can add more later, never change or remove one | `map(object({...}))` | `{}` | No |
| `lambda_triggers` | Trigger name to `lambda_arn` and `event_version` (only `pre_token_generation`) | `map(object({...}))` | `{}` | No |
| `identity_providers` | Sign-in with others, by label: `type`, `client_id`, `client_secret` (`arn`, `json_key`, `version_id`), `scopes`, `attribute_mapping`, `email_domains`, and `apple`, `oidc` or `saml` | `map(object({...}))` | `{}` | No |
| `apis` | Your APIs, by label: `identifier` and `scopes` (name to description) | `map(object({...}))` | `{}` | No |
| `clients` | Your apps, by label. See [Clients](#clients) | `map(object({...}))` | `{}` | No |
| `domain` | Sign-in page: `prefix`, `custom` (`name`, `certificate_arn`), or both | `object({...})` | `null` | No |
| `groups` | Name to `description`, `precedence` and `role` (`inline_policies`, `managed_policy_arns`, `permissions_boundary_arn`) | `map(object({...}))` | `{}` | No |
| `users` | A few fixed users, by label: `email`, `groups`, `attributes`, `enabled` | `map(object({...}))` | `{}` | No |
| `threat_protection` | **Needs `plus`.** `mode`, `custom_auth_mode`, `block_stolen_passwords`, `low_risk`, `medium_risk`, `high_risk`, `notify_users`, `blocked_ip_ranges`, `trusted_ip_ranges` | `object({...})` | `null` | No |
| `identity_pool` | AWS credentials for users: `clients`, `signed_in_role`, `guest_role` (**public**), `principal_tags` | `object({...})` | `null` | No |
| `aws_service_clients` | Clients that an AWS service made here, by label: `name_prefix`, `cognito_users`, `identity_providers`, `access_token_minutes`, `id_token_minutes` | `map(object({...}))` | `{}` | No |
| `user_pool_logs` | `create`, `types` (`message_errors`, `sign_ins`), `retention_in_days` | `object({...})` | `{}` | No |
| `alarms` | `create`, `sns_topic_arn`, `disabled`, `thresholds`. See [Alarms and alerts](#alarms-and-alerts) | `object({...})` | `{}` | No |
| `alerts` | Messages about changes, by label: `sns_topic_arn`, `events`, `enabled` | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the user pool. For `integration/appsync/graphql` and `analytics/opensearch/domain` | No |
| `arn` | ARN of the user pool. For `network/load-balancer`, `network/waf` and `security/verified-permissions` | No |
| `issuer_url` | Address that signs the tokens. For `integration/api-gateway/http`, and with `/.well-known/openid-configuration` for `ai/bedrock-agentcore` | No |
| `client_ids` | Label to client ID. For `network/load-balancer` and `integration/api-gateway/http` | No |
| `sign_in_domain` | Your own domain, or else the prefix. For `network/load-balancer`. `null` without `domain` | No |
| `custom_domain_target` | `name` and `zone_id` for the alias record in Route 53. `null` without `domain.custom` | No |
| `identity_pool_id` | For `analytics/opensearch/domain` and `observability/cloudwatch/website-monitoring`. `null` without `identity_pool` | No |
| `role_arns` | `signed-in`, `guest` and `group-<name>` to role ARN. For policies of buckets and keys | No |

#### Sandbox test

`tests/sandbox` creates a pool with three clients, a page, an API, a group with a role, an identity pool and logs. Then it changes to the
paid plan and back. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`. The KMS key stays in "Pending deletion" for 7 days.
- It does not test other providers, your own domain, SES, triggers, or if messages arrive.

## AWS References

- Plans: https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-sign-in-feature-plans.html
- What is new and what ended: https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-whats-new.html
- MFA and passkeys: https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-settings-mfa.html
- Clients: https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-settings-client-apps.html
- Sign-in page: https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-user-pools-managed-login.html
- Threat protection: https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-user-pool-settings-threat-protection.html
- Logs: https://docs.aws.amazon.com/cognito/latest/developerguide/exporting-quotas-and-usage.html
- Recovery: https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-point-in-time-recovery.html
- Encryption: https://docs.aws.amazon.com/cognito/latest/developerguide/data-protection.html
- Roles: https://docs.aws.amazon.com/cognito/latest/developerguide/iam-roles.html
- Metrics: https://docs.aws.amazon.com/cognito/latest/developerguide/metrics-for-cognito-user-pools.html
