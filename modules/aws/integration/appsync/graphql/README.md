# AWS AppSync GraphQL Module

Creates a GraphQL API in AWS AppSync: one address where an app asks for exactly the data that it needs, from several databases and
services at once. You bring the schema and the code. The module connects them and makes the roles.

With only a schema you get a private API: only your VPC reaches it, only signed AWS requests may call it, and nobody can read the
schema through it. It can also join the APIs of several teams, see [Merged APIs](#merged-apis).

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[App] -->|url, realtime_url| api[aws_appsync_graphql_api.this]
  cognito[security/cognito] -->|authentication| api
  waf[network/waf] -->|web_acl| api
  schema[schema] --> api
  api --> resolver["aws_appsync_resolver.this[Type.field]"]
  resolver -->|functions| function["aws_appsync_function.this[name]"]
  resolver -->|data_source| source["aws_appsync_datasource.this[label]"]
  function --> source
  source -->|role of its own| backend[Table, function, database, bus, domain, model or HTTPS address]
  api -->|api_logs| logs[Log group]
  kms[security/kms] -->|kms_key_arn| logs
  other[Other GraphQL APIs] -->|merged_api| api
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_appsync_graphql_api.this` | Always | `schema`, `authentication`, `public_access`, `introspection`, the limits, `xray_tracing`, `enhanced_metrics` |
| `aws_appsync_datasource.this["<label>"]` | One for each entry | `data_sources` |
| `module.source_role["<label>"]` ([`security/iam/role`](../../../security/iam/role/README.md)) | One for each data source that needs a role, unless you bring your own | `data_sources` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_appsync_function.this["<name>"]` | One for each entry | `functions` |
| `aws_appsync_resolver.this["<Type.field>"]` | One for each entry | `resolvers` |
| `aws_appsync_api_cache.this[0]` | When set | `cache` |
| `aws_appsync_source_api_association.this["<label>"]`, `module.merge_role[0]` | With a merged API | `merged_api` |
| `aws_appsync_domain_name.this[0]`, `aws_appsync_domain_name_api_association.this[0]` | When set | `domain` |
| `aws_wafv2_web_acl_association.this[0]` | When set | `web_acl` |
| `aws_lambda_permission.authorizer[0]` | With the type `lambda` | `authentication`. Lets only this API call your function |
| `module.log_group[0]`, `module.log_role[0]` | With `api_logs.create` | `api_logs`, `encryption`, `kms_key_arn` |
| `module.alarms` | With `alarms.create` | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |

New functions and data sources are made before old ones are deleted, so a resolver never points to nothing.

#### GraphQL, Events or WebSocket

| You need | Use |
| --- | --- |
| Questions and answers: an app reads and changes data, and hears about changes | This module. Subscriptions come with it |
| Only live messages to many people, such as chat, scores or the status of an order | [`appsync/events`](../events/README.md). No schema, less to build |
| Your own message format, or a server that answers each message of one client | A WebSocket API of API Gateway. Your backend keeps the list of connections and sends to each one. AWS ends a connection after 2 hours |

#### Choosing inputs

| You need | Use |
| --- | --- |
| A field with one step | `resolvers` with `data_source` and `code` |
| A field with several steps, such as check, save, announce | `functions`, and `resolvers` with `functions` |
| A field that a Lambda function answers | `data_source` of type `lambda`, without `code` |
| A field without a database, such as a message to subscribers | A data source with `none = true` |
| Any other AWS service, such as Step Functions or SQS | `http` with `sign` |
| An API that the internet can reach | `public_access = true`. **Decide before the first apply: a change makes a new API** |
| One API from the APIs of several teams or accounts | `merged_api` |

**Code** is JavaScript for the runtime `APPSYNC_JS`. The old templates (VTL) are left out: AWS
[now primarily supports APPSYNC_JS](https://docs.aws.amazon.com/appsync/latest/devguide/configuring-resolvers.html).
AppSync has no `fetch`, no async and no npm packages at run time, see
[the runtime](https://docs.aws.amazon.com/appsync/latest/devguide/supported-features.html). Put names and ARNs into the code
with `templatefile`, as the complete example does.

#### Who may call the API

| `type` | Who | Needs |
| --- | --- | --- |
| `iam` | Roles and users of AWS. The default | `invoke_policy_json` on the role |
| `cognito` | People who sign in with Cognito | `user_pool_id = module.cognito.id`, best with `client_ids` |
| `oidc` | People who sign in with Okta, Entra ID or another provider | `issuer`, best with `client_ids` |
| `lambda` | Whoever your function says yes to | `function_arn`, in the same account |
| `api_key` | Everybody who has the key | A key that you make by hand, see below |

- **The first entry is the default for every field.** The others work only on fields and types with a directive in the schema:
  `@aws_iam`, `@aws_cognito_user_pools`, `@aws_oidc`, `@aws_lambda` or `@aws_api_key`.
- Without `client_ids`, a token of any app of the same pool or issuer works.
- With only `oidc`, AWS [does not compare the issuer](https://docs.aws.amazon.com/appsync/latest/devguide/security-authz.html) in the
  token with yours. Always set `client_ids` then.
- Your function is asked for every request. `cache_seconds` keeps its answer, and a token that you block then works for that long.
- The function can be in another Region, but not in another account. The module gives AppSync the permission to call it, unless
  `create_permission = false`.

#### Cache

`cache` turns it on, and each resolver chooses with its own `cache = { ttl_seconds, keys }`. **`keys` decide who shares an answer:**

| `keys` | Who gets the kept answer |
| --- | --- |
| Left out | The same caller with the same arguments. AWS uses arguments, source and identity |
| `["$context.arguments.id", "$context.identity"]` | The same caller with the same ID |
| Without `$context.identity` | **Everybody with the same arguments.** The plan refuses it without `without_full_identity = true` |

- A check in the code does not help here: AppSync answers from the cache and does not run the code.
- A part such as `$context.identity.sub` also needs the choice. It gives more hits, because the whole identity changes with each token.
  But callers with another type of sign-in may not have this part, and could then share one answer.
- **`api_key` has no identity**, and `lambda` has only the `resolverContext` that your function returns. These callers share answers, also without `keys`.
  Return the ID of the user in `resolverContext`.

#### API keys

The module makes no API key. The provider saves the value of `aws_appsync_api_key` in the state: AWS uses the key itself as its ID.
The type `api_key` still works with a key that you make by hand:

```bash
aws appsync create-api-key --api-id <id> --expires $(( $(date +%s) + 30*24*3600 ))
```

The answer has the key in `id`. Store it in Secrets Manager. A key lives for at most 365 days, and `aws appsync update-api-key`
makes it last longer. AWS recommends keys only for development or for data that anybody may see.

#### Merged APIs

With `merged_api`, this API has no schema of its own. It joins the schemas, data sources and resolvers of other APIs, and each team
keeps working on its own API.

- **Same account:** pass `ready_arn` of each API. It waits until all resolvers exist.
- **Another account:** that account shares its API with [`security/ram`](../../../security/ram/README.md) and the permission
  `AWSRAMPermissionAppSyncSourceApiOperationAccess`. Outside your organization, this account must accept the share first.
  `depends_on` in the example makes Terraform wait for the share, which it cannot see in the ARN.
- The type of the first `authentication` entry of each source must be somewhere in `authentication` of the merged API.
- `auto_merge = true` takes over each change at once. With `false`, run `aws appsync start-schema-merge` after a change.
- **Two APIs with the same field: callers of either one get in.** Mark the field with `@canonical` and its own directive in the API
  that owns it. See [AWS](https://docs.aws.amazon.com/appsync/latest/devguide/merged-api.html).
- An API can be a source of only one merged API, and a merged API cannot be a source.

#### Private API

Without `public_access`, callers need a VPC endpoint for `com.amazonaws.<region>.appsync-api` in the same account and Region
([AWS](https://docs.aws.amazon.com/appsync/latest/devguide/using-private-apis.html)). With private DNS on that endpoint, the VPC can no
longer call **public** AppSync APIs by their normal address. Give those a `domain`. The query editor of the console does not reach a
private API from outside the VPC.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Share `ready_arn` with `security/ram`, and `iam` in `authentication`. Make a permission there: `permissions = { call = { resource_type = "appsync:Apis", actions = ["appsync:GraphQL"] } }`. The caller also needs `appsync:GraphQL` in its own IAM policy. Or join it into a merged API of the other account |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The certificate of `domain` is always in `us-east-1` |
| Copy it to other Regions | Not supported by AWS. Call the module once for each Region, with data that is there too, such as a DynamoDB global table |

A private API that another account calls needs a condition on the VPC endpoint of that account in the RAM permission, see
[AWS](https://docs.aws.amazon.com/appsync/latest/devguide/sharing-graphql-apis.html). A table, OpenSearch domain or signed HTTP service can
be in another Region. A table must be in the account of the API. For a function, event bus or domain of another account, its own policy must
allow the role in `data_source_role_arns`, see [Not confirmed](#not-confirmed).

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_appsync_graphql_api` | `name`, `tags` | `application`, `environment`, `name`, `tags` |
| | `schema`, `query_depth_limit`, `resolver_count_limit` | Same name |
| | `authentication_type`, `user_pool_config`, `openid_connect_config`, `lambda_authorizer_config`, `additional_authentication_provider` | `authentication` |
| | `visibility`, `introspection_config`, `xray_enabled`, `enhanced_metrics_config` | `public_access`, `introspection`, `xray_tracing`, `enhanced_metrics` |
| | `log_config` | `api_logs` |
| | `api_type`, `merged_api_execution_role_arn` | `merged_api` |
| `aws_appsync_datasource` | `name`, `description`, `type`, `service_role_arn` and one block for each type | `data_sources` |
| | `elasticsearch_config`; `use_caller_credentials`, `versioned`, `delta_sync_config` of DynamoDB | Not used, see [Not covered](#not-covered) |
| `aws_appsync_function` | `name`, `data_source`, `code`, `runtime`, `description`, `max_batch_size` | `functions` |
| | `request_mapping_template`, `response_mapping_template`, `function_version`, `sync_config` | Not used |
| `aws_appsync_resolver` | `type`, `field`, `kind`, `data_source`, `pipeline_config`, `code`, `runtime`, `caching_config`, `max_batch_size` | `resolvers` |
| | `request_template`, `response_template`, `sync_config` | Not used |
| `aws_appsync_api_cache` | `type`, `api_caching_behavior`, `ttl` | `cache` |
| | `at_rest_encryption_enabled`, `transit_encryption_enabled` | Always true |
| `aws_appsync_source_api_association` | `merged_api_id`, `source_api_arn`, `description`, `source_api_association_config` | `merged_api` |
| | `merged_api_arn`, `source_api_id`, `timeouts` | Not used: the others name the same |
| `aws_appsync_domain_name`, `aws_appsync_domain_name_api_association` | `domain_name`, `certificate_arn` | `domain` |
| All | `region` | Not an input: the provider's Region |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_appsync_api_key` | The key would be in the state, see [API keys](#api-keys) |
| `aws_appsync_type` | Not needed: the types are in `schema`. Both together would overwrite each other |
| `aws_appsync_api`, `aws_appsync_channel_namespace` | In [`appsync/events`](../events/README.md) |
| VTL templates and `function_version` | AWS moved to `APPSYNC_JS` |
| `elasticsearch_config` | Deprecated by AWS. Use `opensearch` |
| `versioned`, `delta_sync_config`, `sync_config` | Only for apps that work offline and merge conflicts later. Few need it |
| `use_caller_credentials` | The table then needs rights for every user. One role for each data source is simpler |
| OpenSearch Serverless as `opensearch` | The rights of its collections work in another way (`aoss`). Whether `http` with `sign` can call one is not confirmed |
| An IAM server certificate for `domain` | ACM renews its certificates itself |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Environment variables for the code | `aws appsync put-graphql-api-environment-variables` ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/38051)) | Use `templatefile`, then everything is in Terraform. Never put secrets there |
| Metrics for single resolvers or data sources (`metricsConfig`) | Console or AWS CLI | `enhanced_metrics` for all of them |
| Cache health metrics | Console, cache settings | Turn on with a large cache |
| Contact of the owner (`ownerContact`) | Console | Use a tag |
| Tags of the domain | `aws appsync tag-resource` | |
| Order of `keys` in `cache` of a resolver | None ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/44513)) | Use one key when your code removes entries with `evictFromApiCache` |

#### What Terraform does not show

- Changes made by hand to the schema: the provider does not read it back.
- API keys, and a merge that failed after a change in a source API. Look at the merged API in the console.

### Security & Compliance Guardrails

- **Private and signed by default.** Public access is a choice, and each API needs authentication.
- **The schema stays hidden.** `introspection` is off. Field names in error messages can still tell something.
- **One role for each data source**, with rights only for the given ARNs. Only this API can use it (`aws:SourceArn`).
- Rights end in `*` only below an ARN that you gave, or below this API: `<table>/index/*`, `<domain>/*`, `<log group>:*`, and for merging
  `<source api>/*` and `<api>/sourceApiAssociations/*`. `invoke_policy_json` covers `<api>/*`, all fields.
- **Protect a public API against big queries** with `query_depth_limit` and `resolver_count_limit`, and against too many with a rate rule in
  `web_acl`. AWS WAF sees only the first 8 KB of a request.
- `full_messages = true` writes headers and data to the logs, which can be tokens and personal data.
- Who may read which row is a question for the code of the resolver: use `ctx.identity`, as `get_order.js` and `on_notify.js` in the example do.
- **A cache does not mix people by default.** Keys without the identity are a choice, see [Cache](#cache).

#### Key policy

Only the log group uses your key. It must allow CloudWatch Logs, `logs.<region>.amazonaws.com`, limited to the log groups
`/aws/appsync/apis/*`. The [complete example](#complete-production-example) has the statement. When your own key encrypts a table, queue or
model, that service says what the role needs: add it with `managed_policy_arns`.

#### Baseline features

| Point | This module |
| --- | --- |
| Deletion protection | Not offered by AWS for AppSync. `alerts` with `deleted` tells you |
| Backup and recovery | Not supported by AWS Backup. The code is the backup. A new API has a new ID and address, so use a `domain` |
| KMS encryption | Only the log group: your key by default, or `aws_key`. The cache is always encrypted, AWS takes no key of yours for it |
| Encryption in transit | Always on: TLS 1.2 or 1.3. `http` and `opensearch` accept only `https://` |
| Logs | Off by default, 3 days when on, in `/aws/appsync/apis/<id>`, the name that AWS fixes |
| Alarms and alerts | Off by default, see below |
| IAM | One role for each data source, one for logs and one for merging. `managed_policy_arns`, `permissions_boundary_arn`, or your own `role` |
| Public access | Off. `public_access = true` turns it on |
| High availability | Regional: AWS runs it in several Availability Zones. Nothing to set |
| Secrets | None in the state. `aurora` takes only the ARN of a secret. The module makes no API keys |
| Cost | You pay for each request. The cache, X-Ray, enhanced metrics and logs are off, see [Cost](#cost) |

#### Alarms

Namespace `AWS/AppSync`, dimension `GraphQLAPIId`
([AWS](https://docs.aws.amazon.com/appsync/latest/devguide/monitoring.html)).

| Key | Metric | Default threshold | What to do |
| --- | --- | --- | --- |
| `server_errors` | `5XXError` | 5 in 5 minutes | Turn on `api_logs`, look at the last change |
| `latency` | `Latency`, average | 3000 ms for 15 minutes | Find the slow data source with `xray_tracing` |
| `connection_errors` | `ConnectServerError` | 5 in 5 minutes | Look at the AWS Health Dashboard |
| `dropped_messages` | `InboundMessageDropped` | 1 in 5 minutes | Ask for a higher quota |
| `client_errors` | `4XXError` | none: set it | Look for expired tokens or an attack |

An error inside a resolver is not a `5XXError`: AppSync answers with status 200 and a list of errors. `enhanced_metrics` counts them.

#### Alerts

They come from CloudTrail through EventBridge, so the account needs a trail.

| Event | Means |
| --- | --- |
| `deleted` | The API was deleted |
| `settings_changed` | Settings, sign-in, environment variables or the cache changed |
| `schema_changed` | A new schema, also when Terraform sends it |
| `keys_changed` | Somebody made, changed or deleted an API key |
| `resolvers_changed` | Resolvers, functions or data sources changed. Not in the default list, because each apply can send many |

#### Cost

AWS charges ([prices](https://aws.amazon.com/appsync/pricing/)):

- Each query and change, each message to a subscriber, and each minute of a WebSocket connection. Nothing when nobody calls.
- **The cache for each hour, also when nobody calls.**
- X-Ray for each trace, enhanced metrics for each metric, logs for each GB.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 AppSync was on none of
the AWS maintenance, sunset or shutdown lists, and the provider marked none of the resources as deprecated.

## Usage Examples

### Minimal Working Example

A private API with one field that a Lambda function answers.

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

module "graphql" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/graphql?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  schema = <<-EOT
    type Order {
      id: ID!
      status: String
    }

    type Query {
      getOrder(id: ID!): Order
    }
  EOT

  data_sources = {
    orders = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders" } }
  }

  resolvers = {
    "Query.getOrder" = { data_source = "orders" }
  }
}
```

### Complete Production Example

A shop with sign-in through Cognito, every kind of data source, and a second API that joins the first one with the catalog of another
account. All IDs are placeholders. The schemas and the code are in [`examples/complete`](examples/complete).

Two things cannot be combined in one call: `merged_api` with a schema of its own, and `domain` with a private API.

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

provider "aws" {
  alias  = "catalog"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id        = "111122223333"
  region            = "us-east-1"
  topic_arn         = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-api-alerts"
  state_machine_arn = "arn:aws:states:${local.region}:${local.account_id}:stateMachine:returns"
  model_id          = "amazon.nova-lite-v1:0"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "api"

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
  name        = "api-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-orders-graphql-*"
  }

  policy_statements = {
    Events = {
      actions            = ["sns:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:${local.region}:${local.account_id}:rule/shop-prod-orders-graphql-*"] }]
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

  groups = { managers = {} }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/graphql?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  tags        = { Team = "orders" }

  schema               = file("${path.module}/schema.graphql")
  public_access        = true
  introspection        = false
  query_depth_limit    = 8
  resolver_count_limit = 200

  authentication = [
    {
      type             = "cognito"
      user_pool_id     = module.cognito.id
      client_ids       = [module.cognito.client_ids["web"]]
      allow_by_default = true
    },
    { type = "iam" },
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

  data_sources = {
    orders = {
      description = "Table with all orders."
      dynamodb    = { table_arn = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/orders" }
    }

    stock = {
      lambda              = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:check-stock" }
      managed_policy_arns = ["arn:aws:iam::${local.account_id}:policy/stock-key"]
    }

    bus = { eventbridge = { event_bus_arn = "arn:aws:events:${local.region}:${local.account_id}:event-bus/shop" } }

    search = {
      opensearch = {
        domain_arn = "arn:aws:es:${local.region}:${local.account_id}:domain/orders"
        endpoint   = "https://search-orders-abc123.${local.region}.es.amazonaws.com"
      }
    }

    reports = {
      aurora = {
        cluster_arn        = "arn:aws:rds:${local.region}:${local.account_id}:cluster:reports"
        secret_arn         = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:reports-AbCdEf"
        secret_kms_key_arn = module.kms.arn
        database           = "reports"
        schema             = "public"
      }
    }

    returns = {
      http = {
        endpoint = "https://states.${local.region}.amazonaws.com"
        sign = {
          service       = "states"
          region        = local.region
          actions       = ["states:StartExecution"]
          resource_arns = [local.state_machine_arn]
        }
      }
    }

    model = {
      bedrock = {
        model_arns     = ["arn:aws:bedrock:${local.region}::foundation-model/${local.model_id}"]
        guardrail_arns = ["arn:aws:bedrock:${local.region}:${local.account_id}:guardrail/abc123def456"]
      }
    }

    code = { none = true }
  }

  functions = {
    check_stock = {
      data_source    = "stock"
      description    = "Is the product there?"
      max_batch_size = 10
    }

    save_order = {
      data_source = "orders"
      code        = file("${path.module}/resolvers/save_order.js")
    }

    announce_order = {
      data_source = "bus"
      code        = file("${path.module}/resolvers/announce_order.js")
    }
  }

  resolvers = {
    "Query.getOrder" = {
      data_source = "orders"
      code        = file("${path.module}/resolvers/get_order.js")
      cache       = { ttl_seconds = 60, keys = ["$context.arguments.id", "$context.identity"] }
    }

    "Query.searchOrders" = {
      data_source = "search"
      code        = file("${path.module}/resolvers/search_orders.js")
    }

    "Query.report" = {
      data_source = "reports"
      code        = file("${path.module}/resolvers/report.js")
    }

    "Query.summary" = {
      data_source = "model"
      code        = templatefile("${path.module}/resolvers/summary.js.tftpl", { model_id = local.model_id })
    }

    "Mutation.placeOrder" = { functions = ["check_stock", "save_order", "announce_order"] }

    "Mutation.startReturn" = {
      data_source = "returns"
      code        = templatefile("${path.module}/resolvers/start_return.js.tftpl", { state_machine_arn = local.state_machine_arn })
    }

    "Mutation.notify" = {
      data_source = "code"
      code        = file("${path.module}/resolvers/notify.js")
    }

    "Subscription.onNotify" = {
      data_source = "code"
      code        = file("${path.module}/resolvers/on_notify.js")
    }
  }

  cache = {
    type        = "SMALL"
    behavior    = "PER_RESOLVER_CACHING"
    ttl_seconds = 300
  }

  domain = {
    name            = "orders.example.com"
    certificate_arn = "arn:aws:acm:us-east-1:${local.account_id}:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  web_acl                  = { arn = "arn:aws:wafv2:${local.region}:${local.account_id}:regional/webacl/shop/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  api_logs = {
    create            = true
    level             = "ERROR"
    full_messages     = false
    retention_in_days = 3
  }

  xray_tracing     = true
  enhanced_metrics = ["resolvers", "data_sources", "operations"]

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["connection_errors"]
    thresholds    = { latency = 2000, client_errors = 500 }
  }

  alerts = {
    changes = {
      sns_topic_arn = module.topic.arn
      events        = ["deleted", "settings_changed", "schema_changed", "resolvers_changed", "keys_changed"]
      enabled       = true
    }
  }
}

module "worker_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "shipping"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies  = { call-orders = { json = module.orders.invoke_policy_json } }
}

module "catalog" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/graphql?ref=<version>"
  providers = { aws = aws.catalog }

  application = "shop"
  environment = "prod"
  name        = "catalog"
  schema      = file("${path.module}/catalog.graphql")

  data_sources = {
    products = {
      dynamodb = { table_arn = "arn:aws:dynamodb:${local.region}:444455556666:table/products", read_only = true }
    }
  }

  resolvers = {
    "Query.getProduct" = {
      data_source = "products"
      code        = file("${path.module}/resolvers/get_product.js")
    }
  }
}

module "catalog_share" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.catalog }

  application = "shop"
  environment = "prod"
  name        = "catalog"

  shares = {
    api = {
      resource_arns = [module.catalog.ready_arn]
      share_with    = [local.account_id]
      permissions   = ["AWSRAMPermissionAppSyncSourceApiOperationAccess"]
    }
  }
}

module "shop" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/graphql?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "all"
  public_access = true

  authentication = [
    { type = "cognito", user_pool_id = module.cognito.id },
    { type = "iam" },
    { type = "oidc", issuer = "https://partner.example.com", client_ids = ["shop"] },
    { type = "lambda", function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:check-token" },
  ]

  merged_api = {
    sources = {
      orders  = { api_arn = module.orders.ready_arn, description = "Orders of the shop." }
      catalog = { api_arn = module.catalog.ready_arn, auto_merge = false }
    }
  }

  depends_on = [module.catalog_share]
}

output "url" {
  description = "Address for queries and changes."
  value       = module.shop.url
}

output "realtime_url" {
  description = "Address for subscriptions."
  value       = module.shop.realtime_url
}

output "domain_target" {
  description = "Target of the DNS record."
  value       = module.orders.domain_target
}

output "domain_zone_id" {
  description = "Zone of the DNS record."
  value       = module.orders.domain_zone_id
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. The whole name has at most 128 characters. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `schema` | The GraphQL schema as text, at most 1 MB. Needed unless `merged_api` is set. | `string` | `null` | No |
| `authentication` | List of `{ type, user_pool_id, allow_by_default = true, issuer, client_ids = [], auth_ttl_ms, iat_ttl_ms, function_arn, cache_seconds = 0, token_pattern, create_permission = true }`. The first one is the default. See [Who may call the API](#who-may-call-the-api). | `list(object({...}))` | `[{ type = "iam" }]` | No |
| `public_access` | The internet can reach the API. A change replaces it. | `bool` | `false` | No |
| `introspection` | Callers can read the schema. | `bool` | `false` | No |
| `query_depth_limit` | Levels in one query, 1 to 75. 0 is no limit. | `number` | `0` | No |
| `resolver_count_limit` | Resolvers in one request, 1 to 10000. 0 is the limit of AWS. | `number` | `0` | No |
| `data_sources` | Label to one of `dynamodb = { table_arn, read_only = false }`, `lambda = { function_arn }`, `aurora = { cluster_arn, secret_arn, secret_kms_key_arn, database, schema }`, `eventbridge = { event_bus_arn }`, `opensearch = { domain_arn, endpoint }`, `http = { endpoint, sign = { service, region, actions, resource_arns } }`, `bedrock = { model_arns, guardrail_arns = [] }`, `none = true`; and `description`, `role = { arn }`, `managed_policy_arns = []`. | `map(object({...}))` | `{}` | No |
| `functions` | Name to `{ data_source, code, description, max_batch_size }`. `code` can be left out for `lambda`. | `map(object({...}))` | `{}` | No |
| `resolvers` | `"Type.field"` to `{ data_source }` or `{ functions }`, with `code`, `max_batch_size` and `cache = { ttl_seconds, keys = [], without_full_identity = false }`. See [Cache](#cache). | `map(object({...}))` | `{}` | No |
| `cache` | `{ type = "SMALL", behavior = "PER_RESOLVER_CACHING", ttl_seconds = 300 }`. Costs money for each hour. | `object({...})` | `null` | No |
| `merged_api` | `{ sources, role, managed_policy_arns = [] }`. `sources` is label to `{ api_arn, description, auto_merge = true }`. A change to or from it replaces the API. | `object({...})` | `null` | No |
| `xray_tracing` | Traces to AWS X-Ray. | `bool` | `false` | No |
| `enhanced_metrics` | `resolvers`, `data_sources` and `operations`. | `set(string)` | `[]` | No |
| `permissions_boundary_arn` | Boundary for every role that the module makes. | `string` | `null` | No |
| `web_acl` | `{ arn }` of a regional web ACL in the same Region. | `object({...})` | `null` | No |
| `domain` | `{ name, certificate_arn }`, with a certificate in `us-east-1`. Needs `public_access`. | `object({...})` | `null` | No |
| `encryption` | Log group: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your key. Needed exactly with `api_logs.create` and `customer_key`. | `string` | `null` | No |
| `api_logs` | `{ create = false, level = "ERROR", full_messages = false, retention_in_days = 3, role, managed_policy_arns = [] }`. | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the API. For `create-api-key` and other AWS CLI commands. | No |
| `arn` | ARN of the API. | No |
| `ready_arn` | The same ARN, when all resolvers exist. For `merged_api` of another call and `shares` of `security/ram`. | No |
| `url` | Address for queries and changes. For the app. | No |
| `realtime_url` | WebSocket address for subscriptions. For the app. | No |
| `domain_target` | CloudFront name for the DNS record. Null without `domain`. | No |
| `domain_zone_id` | Its zone ID, for an alias record in Route 53. Null without `domain`. | No |
| `invoke_policy_json` | Lets a role call every field. For `inline_policies` of `security/iam/role`. | No |
| `data_source_role_arns` | Label to role. For the policy of a table, domain, function or key, also in another account. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `public_access`, or adding or removing `merged_api` | **A new API with a new ID and address.** API keys made by hand are gone. A `domain` moves to the new one |
| `application`, `environment`, `name` | The API gets the new name in place. Roles, alarms and alerts are made again |
| `domain.name`, `domain.certificate_arn` | Replaces the domain. It does not answer for some minutes |
| A label or name in `data_sources` or `functions` | The new one is made, the resolvers change, the old one goes |
| `event_bus_arn` or anything else of an `eventbridge` source | **Use a new label.** The provider forgets the bus in an update (seen in the code of 6.75.0), so AWS can refuse it |
| A field removed from `schema` | AWS deletes its resolver too. Remove it from `resolvers` in the same change |
| A field renamed | Add the new one, move the apps, then remove the old one |
| `cache` | `type`, `behavior` and `ttl_seconds` change in place. The cache can be empty after it |
| `api_logs.create = false` | **Deletes the log group and its logs** |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| The field is `null`, without an error | It has no resolver | Add it to `resolvers` |
| `Unauthorized` on some fields | The type of sign-in is not the first one, and the field has no directive | Add the directive, such as `@aws_iam`, to the field **and** to the type that it returns |
| `MappingTemplate` or `Code` errors | The code throws, or returns the wrong shape | Turn on `api_logs`, or use `aws appsync evaluate-code` |
| Access denied in an answer | The role has no right on the table, key or model | `managed_policy_arns` for your own KMS keys, and the policy of the other side |
| No logs arrive | The role is not accepted | See [Not confirmed](#not-confirmed) |
| `ResourceAlreadyExistsException` for the log group | Somebody turned on logs by hand before | Import it, or delete it |
| The domain does not answer | No DNS record | Alias record with `domain_target` and `domain_zone_id` |
| `MERGE_FAILED` | Two sources have the same field in different ways | `@canonical`, `@hidden` or `@renamed` in one of them |

#### Not confirmed

These need the sandbox test: AWS does not write about them.

- That AppSync sends `aws:SourceAccount` when it takes on the roles for logs and merging. AWS confirms it only for the roles of data sources.
- That the log role works without `logs:CreateLogGroup`. The policy of AWS has it; here the log group already exists.
- That AWS turns off `enhanced_metrics` when they are left out of an update.
- That a data source can be an event bus or OpenSearch domain of another account. For a Lambda function AWS [says yes](https://docs.aws.amazon.com/appsync/latest/devguide/attaching-a-data-source.html).
- That the CloudTrail events behind `alerts` always have `apiId`. AWS shows it only for `CreateApiKey`.

#### Quotas

50 APIs for each Region, 1 MB for the schema, 32 KB of code for each function and resolver, 10 functions in a pipeline, 30 seconds for a
request, 5 MB for an answer of a resolver, 10 sources for a merged API. The number of APIs, sources and requests can be raised. See
[the quotas](https://docs.aws.amazon.com/general/latest/gr/appsync.html).

#### Sandbox test

`tests/sandbox` creates a private API, then a public one with roles, logs, metrics and a pipeline, takes most of it away again, and joins it
into a merged API. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`. A helper makes a table and a Lambda function with CloudFormation.
- The KMS key stays in "Pending deletion" for 7 days.
- It does not test the cache, a domain, WAF, Cognito, Aurora, OpenSearch, another account, or if a query gives the right answer.

## AWS References

- AppSync: https://docs.aws.amazon.com/appsync/latest/devguide/what-is-appsync.html
- Sign-in: https://docs.aws.amazon.com/appsync/latest/devguide/security-authz.html
- Code: https://docs.aws.amazon.com/appsync/latest/devguide/resolver-reference-js-version.html
- Bedrock: https://docs.aws.amazon.com/appsync/latest/devguide/resolver-reference-bedrock-js.html
- Cache: https://docs.aws.amazon.com/appsync/latest/devguide/enabling-caching.html
- Domain: https://docs.aws.amazon.com/appsync/latest/devguide/custom-domain-name.html
- WAF: https://docs.aws.amazon.com/appsync/latest/devguide/WAF-Integration.html
- Limits and introspection: https://docs.aws.amazon.com/appsync/latest/devguide/configuration-limits.html
