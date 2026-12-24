# AWS AppSync Events Module

Creates an Event API in AWS AppSync: a WebSocket service for live messages without GraphQL. A backend or an app sends an event to a channel
such as `/orders/123`, and everybody who listens to this channel gets it at once. AWS keeps all the connections. There is no server.

With one channel namespace you get an API that takes only signed AWS requests. **An Event API is always reachable from the internet:** AWS has no
private one. Nobody gets in without authentication.

### Architecture & Managed Resources

```mermaid
flowchart LR
  publisher[Backend or app] -->|http_host| api[aws_appsync_api.this]
  app[App or screen] <-->|realtime_host, WebSocket| api
  cognito[security/cognito] -->|authentication| api
  waf[network/waf] -->|web_acl| api
  api --> channel["aws_appsync_channel_namespace.this[name]"]
  channel -->|on_publish, on_subscribe| source["aws_appsync_datasource.this[label]"]
  source -->|role of its own| backend[Table, function, database, bus, domain, model or HTTPS address]
  api -->|api_logs| logs[Log group]
  kms[security/kms] -->|kms_key_arn| logs
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_appsync_api.this` | Always | `authentication`, `connect_with`, `publish_with`, `subscribe_with` |
| `aws_appsync_channel_namespace.this["<name>"]` | One for each entry | `channels` |
| `aws_appsync_datasource.this["<label>"]` | One for each entry | `data_sources` |
| `module.source_role["<label>"]` ([`security/iam/role`](../../../security/iam/role/README.md)) | One for each data source that needs a role, unless you bring your own | `data_sources` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_appsync_domain_name.this[0]`, `aws_appsync_domain_name_api_association.this[0]` | When set | `domain` |
| `aws_wafv2_web_acl_association.this[0]` | When set | `web_acl` |
| `aws_lambda_permission.authorizer[0]` | With the type `lambda` | `authentication`. Lets only this API call your function |
| `module.log_group[0]`, `module.log_role[0]` | With `api_logs.create` | `api_logs`, `encryption`, `kms_key_arn` |
| `module.alarms` | With `alarms.create` | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |

New data sources are made before old ones are deleted, so a channel never points to nothing.

#### GraphQL, Events or WebSocket

| You need | Use |
| --- | --- |
| Only live messages to many people, such as chat, scores or the status of an order | This module. No schema, less to build |
| Questions and answers: an app reads and changes data, and hears about changes | [`appsync/graphql`](../graphql/README.md) |
| Your own message format, or a server that answers each message of one client | A WebSocket API of API Gateway. Your backend keeps the list of connections and sends to each one. AWS ends a connection after 2 hours |

AppSync does not keep events. Who is not connected misses them. Save them with `on_publish`, as `chat` in the complete example does.

#### Channels

The key in `channels` is the first part of a channel. `chat = {}` gives `/chat` and everything below it, such as `/chat/room-1`. You do not create
these. A client can also listen to `/chat/*`.

| You need | Use |
| --- | --- |
| Pass on every event | `{}` |
| Check, change or drop events | `code` with `onPublish` |
| Decide who may listen to what | `code` with `onSubscribe`, such as `inbox` in the complete example |
| Save each event, or send it on | `code` and `on_publish = { data_source }`. The code then has `request` and `response` |
| A Lambda function that gets the events without other code | `on_publish = { data_source, direct = true }`. `wait = false` calls it and goes on at once |

**Everybody who may subscribe can listen to every channel of the namespace**, unless `onSubscribe` or the IAM policy says no.

Code is JavaScript for the runtime `APPSYNC_JS`: no `fetch`, no async, no npm packages at run time. See
[handlers](https://docs.aws.amazon.com/appsync/latest/eventapi/writing-event-handlers.html).

#### Who may call the API

| `type` | Who | Needs |
| --- | --- | --- |
| `iam` | Roles and users of AWS. The default | `publish_policy_json` or `subscribe_policy_json` on the role |
| `cognito` | People who sign in with Cognito | `user_pool_id = module.cognito.id`, best with `client_ids` |
| `oidc` | People who sign in with Okta, Entra ID or another provider | `issuer`, best with `client_ids` |
| `lambda` | Whoever your function says yes to | `function_arn`, in the same account |
| `api_key` | Everybody who has the key | A key that you make by hand, see below |

There are three doors: `connect_with`, `publish_with` and `subscribe_with`. Each one is open for every type in `authentication`, unless you
limit it. `publish_with` and `subscribe_with` inside a channel replace the general ones for this namespace.

- **Most apps only listen.** Then set `publish_with = ["iam"]`, so that only your backend can send.
- Who subscribes must also be in `connect_with`.
- Without `client_ids`, a token of any app of the same pool or issuer works.
- With only `oidc`, always set `client_ids`. For GraphQL, AWS
  [does not compare the issuer](https://docs.aws.amazon.com/appsync/latest/devguide/security-authz.html) then. Whether that is also true for Event APIs is
  not confirmed.
- Your function is asked for every connect, publish and subscribe. `cache_seconds` keeps its answer, and a token that you block then works for that
  long.
- The function must be in the same account. The module gives AppSync the permission to call it, unless
  `create_permission = false`.

#### API keys

The module makes no API key. The provider saves the value of `aws_appsync_api_key` in the state: AWS uses the key itself as its ID.
The type `api_key` still works with a key that you make by hand:

```bash
aws appsync create-api-key --api-id <id> --expires $(( $(date +%s) + 30*24*3600 ))
```

The answer has the key in `id`. Store it in Secrets Manager. A key lives for at most 365 days, and `aws appsync update-api-key` makes it last
longer. In an app or website everybody can read the key, so use it only for channels that anybody may hear, never in `publish_with`.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | AWS cannot share an Event API with RAM. For `iam`, make a role here with `trusted_principals`, as `publisher_role` in the complete example. The other types work from everywhere |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The certificate of `domain` is always in `us-east-1` |
| Copy it to other Regions | Not supported by AWS. Call the module once for each Region. An event reaches only listeners of its own Region, so publish to each one |

A table must be in the account of the API, but can be in another Region. For a function, event bus or domain of another account, its own policy
must allow the role in `data_source_role_arns`, see [Not confirmed](#not-confirmed).

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_appsync_api` | `name`, `tags` | `application`, `environment`, `name`, `tags` |
| | `event_config.auth_provider` | `authentication` |
| | `connection_auth_mode`, `default_publish_auth_mode`, `default_subscribe_auth_mode` | `connect_with`, `publish_with`, `subscribe_with` |
| | `event_config.log_config` | `api_logs` |
| | `owner_contact` | Not used: a tag does the same |
| `aws_appsync_channel_namespace` | `name`, `code_handlers`, `handler_configs`, `publish_auth_mode`, `subscribe_auth_mode`, `tags` | `channels`, `tags` |
| `aws_appsync_datasource` | `name`, `description`, `type`, `service_role_arn` and one block for each type | `data_sources` |
| | `elasticsearch_config`; `use_caller_credentials`, `versioned`, `delta_sync_config` of DynamoDB | Not used, see [Not covered](#not-covered) |
| `aws_appsync_domain_name`, `aws_appsync_domain_name_api_association` | `domain_name`, `certificate_arn` | `domain` |
| All | `region` | Not an input: the provider's Region |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_appsync_api_key` | The key would be in the state, see [API keys](#api-keys) |
| GraphQL, its resolvers and its cache | In [`appsync/graphql`](../graphql/README.md) |
| `elasticsearch_config` | Deprecated by AWS. Use `opensearch` |
| `versioned`, `delta_sync_config`, `use_caller_credentials` | For GraphQL apps that work offline, or with rights for each user |
| Two user pools or two issuers in one API | A channel names only the type, so it could not tell them apart |
| An IAM server certificate for `domain` | ACM renews its certificates itself |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| X-Ray tracing | Neither the provider nor `CreateApi` of AWS takes it. The provider only reads `xray_enabled` | Use the logs |
| Tags of the domain | `aws appsync tag-resource` | |

#### What Terraform does not show

- API keys, open connections, and channels below a namespace.

### Security & Compliance Guardrails

- **Signed by default.** Without `authentication`, only roles and users of your account with an IAM policy get in.
- **One role for each data source**, with rights only for the given ARNs. Only this API can use it (`aws:SourceArn`).
- The rights end in `*` in four places: `<table>/index/*`, `<domain>/*`, `<log group>:*`, and `<api>/channelNamespace/*` in both policy outputs. They stay inside
  the ARN that you gave, or this API.
- `web_acl` limits addresses and the number of requests. AWS WAF sees only the first 8 KB of a request.
- `level = "ALL"` writes events to the logs, which can be personal data.

#### Key policy

Only the log group uses your key. It must allow CloudWatch Logs, `logs.<region>.amazonaws.com`, limited to the log groups
`/aws/appsync/apis/*`. The [complete example](#complete-production-example) has the statement. When your own key encrypts a table or model, that
service says what the role needs: add it with `managed_policy_arns`.

#### Baseline features

| Point | This module |
| --- | --- |
| Deletion protection | Not offered by AWS for AppSync. `alerts` with `deleted` tells you |
| Backup and recovery | Not supported by AWS Backup. The code is the backup, and AppSync keeps no events. A new API has a new ID and hosts, so use a `domain` |
| KMS encryption | Only the log group: your key by default, or `aws_key` |
| Encryption in transit | Always on: HTTPS and WSS, TLS 1.2 or 1.3 |
| Logs | Off by default, 3 days when on, in `/aws/appsync/apis/<id>`, the name that AWS fixes |
| Alarms and alerts | Off by default, see below |
| IAM | One role for each data source and one for logs. `managed_policy_arns`, `permissions_boundary_arn`, or your own `role` |
| Public access | **Public by nature:** AWS has no private Event API, so there is no switch. Authentication is always on |
| High availability | Regional: AWS runs it in several Availability Zones. Nothing to set |
| Secrets | None in the state. `aurora` takes only the ARN of a secret. The module makes no API keys |
| Cost | You pay for each operation and connection minute, nothing when idle. Logs are off |

#### Alarms

Namespace `AWS/AppSync`. The alarms are queries over the whole API (`EventAPIId`), because AWS counts most things for each namespace
([AWS](https://docs.aws.amazon.com/appsync/latest/eventapi/cw-metrics.html)).

| Key | Metric | Default threshold | What to do |
| --- | --- | --- | --- |
| `server_errors` | `5XXError` | 5 in 5 minutes | Turn on `api_logs`, look at the last change |
| `latency` | `Latency`, average | 3000 ms for 15 minutes | Look at the handlers and their data sources |
| `failed_events` | `FailedEvents` | 1 in 5 minutes | Look at the handler |
| `connection_errors` | `ConnectServerError` | 5 in 5 minutes | Look at the AWS Health Dashboard |
| `dropped_messages` | `InboundMessageDropped` | 1 in 5 minutes | Ask for a higher quota |
| `client_errors` | `4XXError` | none: set it | Look for expired tokens or an attack |

`5XXError`, `4XXError` and `Latency` count only publishing over HTTP.

#### Alerts

They come from CloudTrail through EventBridge, so the account needs a trail.

| Event | Means |
| --- | --- |
| `deleted` | The API was deleted |
| `settings_changed` | Sign-in or logs changed |
| `keys_changed` | Somebody made, changed or deleted an API key |
| `channels_changed` | Channels or data sources changed. Not in the default list, because each apply can send many |

#### Cost

AWS charges ([prices](https://aws.amazon.com/appsync/pricing/)) for each operation (an event in, an event out to one listener, a handler run, a
connect, a subscribe, a ping) and for each minute of a connection. Many listeners on a busy channel cost the most: one event to 1,000 people is
1,000 operations.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 AppSync was on none of
the AWS maintenance, sunset or shutdown lists, and the provider marked none of the resources as deprecated.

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

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/events?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "live"

  channels = {
    orders = {}
  }
}
```

### Complete Production Example

Live messages for a shop: a chat that is saved, an inbox for each person, orders that also go to EventBridge, scores from a Lambda function, and a
channel for partners. All IDs are placeholders. The code is in [`examples/complete`](examples/complete). The other data sources (`aurora`,
`opensearch`, `http`, `bedrock`) look the same as in the [example of `appsync/graphql`](../graphql/README.md#complete-production-example).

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

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-live-alerts"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "live"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/appsync/apis/*"]
      }]
    }
  }

  service_principals = {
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

module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "live-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-live-events-*"
  }

  policy_statements = {
    Events = {
      actions            = ["sns:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:${local.region}:${local.account_id}:rule/shop-prod-live-events-*"] }]
    }
  }
}

module "cognito" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "login"

  clients = {
    web = { callback_urls = ["https://shop.example.com/callback"] }
  }
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/events?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "live"
  tags        = { Team = "shop" }

  authentication = [
    { type = "iam" },
    {
      type         = "cognito"
      user_pool_id = module.cognito.id
      client_ids   = [module.cognito.client_ids["web"]]
    },
    {
      type        = "oidc"
      issuer      = "https://partner.example.com"
      client_ids  = ["shop"]
      auth_ttl_ms = 3600000
      iat_ttl_ms  = 3600000
    },
    {
      type              = "lambda"
      function_arn      = "arn:aws:lambda:${local.region}:${local.account_id}:function:check-token"
      cache_seconds     = 60
      token_pattern     = "^shop-[A-Za-z0-9]+$"
      create_permission = true
    },
  ]

  connect_with   = ["iam", "cognito", "oidc", "lambda"]
  publish_with   = ["iam"]
  subscribe_with = ["iam", "cognito"]

  data_sources = {
    messages = {
      description = "Table with all chat messages."
      dynamodb    = { table_arn = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/chat" }
    }

    bus = { eventbridge = { event_bus_arn = "arn:aws:events:${local.region}:${local.account_id}:event-bus/shop" } }

    score = {
      lambda              = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:score" }
      managed_policy_arns = ["arn:aws:iam::${local.account_id}:policy/score-key"]
    }
  }

  channels = {
    chat = {
      code           = file("${path.module}/handlers/chat.js")
      on_publish     = { data_source = "messages" }
      publish_with   = ["cognito"]
      subscribe_with = ["cognito"]
    }

    inbox = {
      code           = file("${path.module}/handlers/inbox.js")
      subscribe_with = ["cognito"]
    }

    orders = {
      code       = file("${path.module}/handlers/orders.js")
      on_publish = { data_source = "bus" }
    }

    scores = {
      on_publish   = { data_source = "score", direct = true, wait = true }
      on_subscribe = { data_source = "score", direct = true, wait = false }
    }

    partners = {
      subscribe_with = ["oidc", "lambda"]
    }
  }

  domain = {
    name            = "live.example.com"
    certificate_arn = "arn:aws:acm:us-east-1:${local.account_id}:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  web_acl                  = { arn = "arn:aws:wafv2:${local.region}:${local.account_id}:regional/webacl/shop/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  api_logs = {
    create            = true
    level             = "ERROR"
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["connection_errors"]
    thresholds    = { latency = 1000, client_errors = 500 }
  }

  alerts = {
    changes = {
      sns_topic_arn = module.topic.arn
      events        = ["deleted", "settings_changed", "channels_changed", "keys_changed"]
      enabled       = true
    }
  }
}

module "publisher_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "live-publisher"
  trusted_services   = ["lambda.amazonaws.com"]
  trusted_principals = { warehouse = { arns = ["arn:aws:iam::444455556666:role/warehouse"] } }
  inline_policies    = { publish = { json = module.events.publish_policy_json } }
}

module "screen_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "live-screen"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { subscribe = { json = module.events.subscribe_policy_json } }
}

output "http_host" {
  description = "Host for publishing."
  value       = module.events.http_host
}

output "realtime_host" {
  description = "Host for the WebSocket."
  value       = module.events.realtime_host
}

output "domain_target" {
  description = "Target of the DNS record."
  value       = module.events.domain_target
}

output "domain_zone_id" {
  description = "Zone of the DNS record."
  value       = module.events.domain_zone_id
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. The whole name has at most 50 letters, digits, `_` and `-`. | `string` | `**Required**` | Yes |
| `channels` | Name of the namespace to `{ code, publish_with, subscribe_with, on_publish, on_subscribe }`. The last two are `{ data_source, direct = false, wait = true }`. At least one entry. | `map(object({...}))` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `authentication` | List of `{ type, user_pool_id, issuer, client_ids = [], auth_ttl_ms, iat_ttl_ms, function_arn, cache_seconds = 0, token_pattern, create_permission = true }`, each type once. See [Who may call the API](#who-may-call-the-api). | `list(object({...}))` | `[{ type = "iam" }]` | No |
| `connect_with` | Types that may open a WebSocket. Null is all. | `set(string)` | `null` | No |
| `publish_with` | Types that may send. Null is all. | `set(string)` | `null` | No |
| `subscribe_with` | Types that may listen. Null is all. | `set(string)` | `null` | No |
| `data_sources` | Label to one of `dynamodb = { table_arn, read_only = false }`, `lambda = { function_arn }`, `aurora = { cluster_arn, secret_arn, secret_kms_key_arn, database, schema }`, `eventbridge = { event_bus_arn }`, `opensearch = { domain_arn, endpoint }`, `http = { endpoint, sign = { service, region, actions, resource_arns } }`, `bedrock = { model_arns, guardrail_arns = [] }`; and `description`, `role = { arn }`, `managed_policy_arns = []`. | `map(object({...}))` | `{}` | No |
| `permissions_boundary_arn` | Boundary for every role that the module makes. | `string` | `null` | No |
| `web_acl` | `{ arn }` of a regional web ACL in the same Region. | `object({...})` | `null` | No |
| `domain` | `{ name, certificate_arn }`, with a certificate in `us-east-1`. | `object({...})` | `null` | No |
| `encryption` | Log group: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your key. Needed exactly with `api_logs.create` and `customer_key`. | `string` | `null` | No |
| `api_logs` | `{ create = false, level = "ERROR", retention_in_days = 3, role, managed_policy_arns = [] }`. | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the API. For `create-api-key` and other AWS CLI commands. | No |
| `arn` | ARN of the API. | No |
| `http_host` | Host for publishing: `https://<host>/event`. For the app. | No |
| `realtime_host` | Host for the WebSocket: `wss://<host>/event/realtime`. For the app. | No |
| `domain_target` | CloudFront name for the DNS record. Null without `domain`. | No |
| `domain_zone_id` | Its zone ID, for an alias record in Route 53. Null without `domain`. | No |
| `publish_policy_json` | Lets a role publish to every channel. For `inline_policies` of `security/iam/role`. | No |
| `subscribe_policy_json` | Lets a role listen to every channel. For `inline_policies` of `security/iam/role`. | No |
| `data_source_role_arns` | Label to role. For the policy of a domain, function or key, also in another account. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | The API gets the new name in place. Roles, alarms and alerts are made again |
| A key in `channels` | A new namespace. Listeners of the old one get nothing more |
| `code`, `publish_with`, `subscribe_with` | In place. AWS needs a moment to use it everywhere |
| `domain.name`, `domain.certificate_arn` | Replaces the domain. It does not answer for some minutes |
| A label in `data_sources` | The new one is made, the channels change, the old one goes |
| `event_bus_arn` or anything else of an `eventbridge` source | **Use a new label.** The provider forgets the bus in an update (seen in the code of 6.75.0), so AWS can refuse it |
| `api_logs.create = false` | **Deletes the log group and its logs** |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `UnauthorizedException` | The type is not in `connect_with`, or not in `publish_with` or `subscribe_with` of the channel | Add it |
| An event does not arrive | The namespace is not in `channels`, or `onPublish` does not return the event | Return `ctx.events` |
| `403` when publishing | The code calls `util.error` or `util.unauthorized` | Turn on `api_logs` |
| Only a part of the events arrives | AWS takes at most 5 events in one request | Send more requests |
| No logs arrive | The role is not accepted | See [Not confirmed](#not-confirmed) |
| The domain does not answer | No DNS record | Alias record with `domain_target` and `domain_zone_id` |

#### Not confirmed

These need the sandbox test: AWS does not write about them.

- That AppSync sends `aws:SourceAccount` when it takes on the role for logs. AWS confirms it only for the roles of data sources.
- That the log role works without `logs:CreateLogGroup`. The policy of AWS has it; here the log group already exists.
- That the function of the type `lambda` can be in another Region. AWS offers the choice for GraphQL; the permission is made in the Region of the function.
- That a data source can be an event bus or OpenSearch domain of another account. For a Lambda function AWS [says yes](https://docs.aws.amazon.com/appsync/latest/devguide/attaching-a-data-source.html).
- That the CloudTrail events behind `alerts` always have `apiId`. AWS shows it only for `CreateApiKey`.

#### Quotas

50 APIs for each Region, 50 namespaces for each API, 5 events in one request, 240 KB for an event, 5 parts in a channel with 50 characters each,
2,000 connects and 10,000 events in for each second, 200 subscriptions for each connection. The number of APIs, namespaces, connects, events and
subscriptions can be raised. See [the quotas](https://docs.aws.amazon.com/general/latest/gr/appsync.html).

#### Sandbox test

`tests/sandbox` creates an API with the defaults, then one with a table, a function, a bus, logs and alarms, and takes most of it away again. How to
run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`. A helper makes a table and a Lambda function with CloudFormation.
- The KMS key stays in "Pending deletion" for 7 days.
- It does not test a domain, WAF, Cognito, Aurora, OpenSearch, Bedrock, or if an event arrives.

## AWS References

- Event APIs: https://docs.aws.amazon.com/appsync/latest/eventapi/event-api-welcome.html
- Sign-in: https://docs.aws.amazon.com/appsync/latest/eventapi/configure-event-api-auth.html
- Data sources: https://docs.aws.amazon.com/appsync/latest/eventapi/data-source-integrations.html
- Publish over HTTP: https://docs.aws.amazon.com/appsync/latest/eventapi/publish-http.html
- WebSocket protocol: https://docs.aws.amazon.com/appsync/latest/eventapi/event-api-websocket-protocol.html
- Domain: https://docs.aws.amazon.com/appsync/latest/eventapi/event-api-custom-domains.html
- WAF: https://docs.aws.amazon.com/appsync/latest/eventapi/using-waf-protect-apis.html
