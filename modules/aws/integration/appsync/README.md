# AWS AppSync GraphQL API Module

Creates an AWS AppSync GraphQL API from a caller-supplied schema, with its authentication
modes, request and field logging to a KMS-encrypted log group, X-Ray tracing, data sources with
least-privilege roles, unit and pipeline resolvers, and optional API cache, custom domain and
alarms. It is the GraphQL front door for Lambda, DynamoDB, OpenSearch, Aurora (Data API),
EventBridge and HTTPS back ends that other modules own.

![Architecture](docs/architecture.svg)

### Architecture & Managed Resources

| Resource | Role | Created when |
| --- | --- | --- |
| `aws_appsync_graphql_api.this` | The API (`api_type = GRAPHQL`), schema, authentication modes, log configuration, X-Ray, visibility, introspection and query limits | Always |
| `module.log_group` (`observability/cloudwatch/log-group`) | `/aws/appsync/apis/<api id>`, encrypted with `kms_key_arn`, retention from `logging.retention_in_days` | Always |
| `module.logging_role` (`security/iam/role`) | Role AppSync assumes to write logs: `logs:CreateLogStream` and `logs:PutLogEvents` on the API log group only | Always |
| `aws_appsync_datasource.this` | One per `data_sources` key | `data_sources` is non-empty |
| `module.data_source_role` (`security/iam/role`) | One least-privilege role per data source that calls AWS (all types except `NONE` and HTTP without `iam_signing`) | Per data source |
| `aws_appsync_function.this` | Pipeline functions | `functions` is non-empty |
| `aws_appsync_resolver.this` | `UNIT` or `PIPELINE` resolvers keyed `<Type>.<field>` | `resolvers` is non-empty |
| `aws_appsync_api_cache.this` | Server-side cache | `cache.create = true` (off by default) |
| `aws_appsync_domain_name.this`, `aws_appsync_domain_name_api_association.this` | Custom domain and its association | `custom_domain.create = true` (off by default) |
| `module.alarms` (`observability/cloudwatch/alarm`) | Alarms `server_errors`, `client_errors`, `latency` | `alarms.create = true` (off by default) |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current` | Inline key check (standard 03 section 3.3) | Always; the module creates no key, alias, key policy or grant |

**Referenced, not owned:** the KMS key, Cognito user pools, OIDC issuers, the Lambda authorizer
and its resource policy, every data source target (functions, tables, domains, clusters, secrets,
buses, HTTPS endpoints), the ACM certificate, the DNS record for the custom domain, the
`appsync-api` interface VPC endpoint for `PRIVATE` APIs, the WAF web ACL association
(`network/waf` takes this module's `arn`) and the SNS topic for alarms. Merged APIs
(`api_type = MERGED`, `aws_appsync_source_api_association`), Event APIs (`aws_appsync_api`,
`aws_appsync_channel_namespace`), `aws_appsync_type`, enhanced metrics and resolver `sync_config`
(Amplify DataStore conflict detection) are out of scope.

**Alarm keys** (`AWS/AppSync`, dimension `GraphQLAPIId`, period 300 seconds, missing data not
breaching). Renaming a key recreates the alarm.

| Key | Metric and statistic | Default threshold | Evaluation |
| --- | --- | --- | --- |
| `server_errors` | `5XXError`, `Sum` | `>= 1` | 1 of 1 |
| `client_errors` | `4XXError`, `Sum` | `>= 100` | 1 of 1 |
| `latency` | `Latency`, `p99` (milliseconds) | `>= 3000` | 3 of 3 |

**Defaults** (the same in every environment; `environment` is a label only):

| Setting | Default | Why |
| --- | --- | --- |
| `api.visibility` | `PRIVATE` | Public exposure is an explicit opt-in (standard 08 section 8.3). A private API is reachable only through an `appsync-api` interface VPC endpoint. Visibility cannot change after creation: a change replaces the API (new ID and URIs). |
| `api.introspection_enabled` | `false` | Hides the schema from unauthenticated discovery; turn on for tooling that needs it |
| `api.xray_enabled` | `true` | Tracing for latency analysis |
| `api.query_depth_limit`, `api.resolver_count_limit` | `0` (AWS defaults: no depth limit, 10,000 resolvers) | Set per API; there is no safe generic value |
| `authentication` | `[{ type = "AWS_IAM" }]` | No shared secret; callers sign with SigV4 |
| `logging.field_log_level` | `ERROR` | Field errors without logging every field |
| `logging.exclude_verbose_content` | `true` | Verbose content includes headers and context, which can carry tokens |
| `logging.retention_in_days` | `30` | |
| `cache` | off; `SMALL`, `PER_RESOLVER_CACHING`, TTL 300 | |

### Security & Compliance Guardrails

- **Encryption at rest.** The log group is encrypted with the caller's customer managed key
  (`kms_key_arn`, ARN only, checked by `data.aws_kms_key.this`: enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account). The API itself has no encryption
  setting. The API cache is always encrypted at rest and in transit by AWS; it does not accept a
  customer managed key (see Deviations).
- **Encryption in transit.** AppSync endpoints are HTTPS and WSS only. HTTP data sources must use
  `https://` (checked at plan), as the AppSync security best practices page advises.
- **Authentication.** At least one mode is required; the first entry of `authentication` is the
  default. API_KEY, AWS_IAM and AWS_LAMBDA may appear once each, and no Cognito pool or OIDC
  issuer twice (AppSync rule).
- **API keys and secrets (standard 06).** `aws_appsync_api_key` stores the key value in state
  (`key` is a computed, sensitive attribute) and provider 6.75.0 has no write-only argument or
  ephemeral resource for it. The module therefore never creates API keys. When `API_KEY` is a mode,
  create keys outside Terraform, for example
  `aws appsync create-api-key --api-id <id output> --expires <epoch seconds>`, and store them in
  Secrets Manager. AWS accepts an expiry 1 to 365 days after creation or update
  (`ApiKeyValidityOutOfBoundsException` otherwise), rounded down to the hour; the default is 7 days.
  An expired key stops working; rotate before expiry (`aws appsync update-api-key`).
- **Least privilege.** Every role trusts only `appsync.amazonaws.com` with an `aws:SourceAccount`
  condition and carries `permissions_boundary_arn` when set. Policies are generated from the
  data source ARNs:

  | Type | Actions | Resources |
  | --- | --- | --- |
  | Logging role | `logs:CreateLogStream`, `logs:PutLogEvents` | `<log group arn>:*` (streams of the API log group) |
  | `AWS_LAMBDA` | `lambda:InvokeFunction` | The function ARN; for an unqualified ARN also `<arn>:*` (its versions and aliases) |
  | `AMAZON_DYNAMODB` | `BatchGetItem`, `GetItem`, `Query`, `Scan`; plus `BatchWriteItem`, `ConditionCheckItem`, `DeleteItem`, `PutItem`, `UpdateItem` unless `read_only` | The table and each named index in `index_names`; the delta sync table (read and write) when set |
  | `AMAZON_OPENSEARCH_SERVICE` | `es:ESHttpDelete`, `ESHttpGet`, `ESHttpHead`, `ESHttpPost`, `ESHttpPut` | `<domain arn>/*` (ESHttp actions authorize per request path) |
  | `RELATIONAL_DATABASE` | `rds-data:BatchExecuteStatement`, `BeginTransaction`, `CommitTransaction`, `ExecuteStatement`, `RollbackTransaction`; `secretsmanager:GetSecretValue`; `kms:Decrypt` when `secret_kms_key_arn` is set | The cluster, the secret, the secret's key |
  | `AMAZON_EVENTBRIDGE` | `events:PutEvents` | The bus |
  | `HTTP` with `iam_signing` | The caller's `actions` (no `*`) | The caller's `resource_arns` (no `*`) |
  | `HTTP` without signing, `NONE` | No role | |

  The only wildcards are the three resource suffixes named above (`:*` on log streams and on an
  unqualified Lambda ARN, `/*` on an OpenSearch domain). No action contains `*`.
- **Logging.** Request and field logging is always on. `NONE` turns off field logs only.
- **Public exposure.** `PRIVATE` by default; `GLOBAL` is an opt-in. Introspection is off by default.
- **No guardrails.** The module writes no SCP, RCP or deny policy (standard 03 section 3.4).
- Security best practices: <https://docs.aws.amazon.com/appsync/latest/devguide/best-practices.html>

#### Caller key policy statements

The module never changes the key policy. Add these when you create the key with `security/kms`
(same account and Region as the API). `<region>`, `<account>` and `<partition>` are the API's.

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| K1 | `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `ArnLike` `kms:EncryptionContext:aws:logs:arn` = `arn:<partition>:logs:<region>:<account>:log-group:/aws/appsync/apis/*` | Write by hand (see below) |
| K2 | The role that runs Terraform | `kms:DescribeKey` | none (AWS adds `kms:ViaService` for Logs) | `key_user_arns`, or the role's IAM policy |
| K3 | `role_arn` output (the logging role), per the `observability/cloudwatch/log-group` README | `kms:Encrypt`, `kms:GenerateDataKey`, `kms:DescribeKey` | `kms:ViaService = logs.<region>.amazonaws.com` | `key_user_arns` |

AppSync fixes the log group name to `/aws/appsync/apis/<api id>`, and the API ID exists only after
the API is created, so the exact encryption context cannot be written before the first apply.
`security/kms` renders encryption-context conditions with `StringEquals` only, so K1 with the
`ArnLike` wildcard above must be added to the key policy by hand. The alternative is two applies:
the first creates the API and fails at the log group; add K1 with `StringEquals` on
`arn:<partition>:logs:<region>:<account>:log-group:<log_group_name output>` and apply again.
When the key policy names `role_arn` in the same apply that creates the role, the first apply can
fail with an invalid-principal error (IAM eventual consistency, standard 05); run the apply again.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.17.0` |
| `hashicorp/aws` | `>= 6.75.0` (validated against 6.75.0 with Terraform 1.17.3) |

Child modules (same repository and tag): `security/iam/role`,
`observability/cloudwatch/log-group`, `observability/cloudwatch/alarm`. The module has no
`provider` block and no `region` input; the calling stack sets the Region.

## Usage Examples

### Minimal Working Example

```hcl
module "appsync" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = module.kms.arn

  schema = {
    definition = <<-EOT
      type Query {
        ping: String
      }
    EOT
  }
}
```

This creates a `PRIVATE` API with IAM authentication, ERROR field logging and X-Ray. See
`examples/minimal`.

### Complete Production Example

```hcl
module "appsync" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
  schema      = { file = "${path.module}/schema.graphql" }

  authentication = [
    { type = "AMAZON_COGNITO_USER_POOLS", cognito = { user_pool_id = module.cognito.user_pool_id } },
    { type = "AWS_IAM" },
  ]

  api                      = { visibility = "GLOBAL", query_depth_limit = 10 }
  logging                  = { retention_in_days = 90 }
  permissions_boundary_arn = var.permissions_boundary_arn

  data_sources = {
    orders_fn    = { type = "AWS_LAMBDA", lambda = { function_arn = module.orders_lambda.arn } }
    orders_table = { type = "AMAZON_DYNAMODB", dynamodb = { table_arn = module.orders_table.arn, index_names = ["byCustomer"] } }
  }

  functions = {
    createOrder = { data_source = "orders_table", code = file("${path.module}/create_order.js") }
    notify      = { data_source = "orders_fn" }
  }

  resolvers = {
    "Query.getOrder" = {
      data_source       = "orders_table"
      request_template  = "{\"version\":\"2018-05-29\",\"operation\":\"GetItem\",\"key\":{\"id\":$util.dynamodb.toDynamoDBJson($ctx.args.id)}}"
      response_template = "$util.toJson($ctx.result)"
      caching           = { ttl = 60, keys = ["$context.arguments.id"] }
    }
    "Query.listOrders"    = { data_source = "orders_fn" }
    "Mutation.placeOrder" = { kind = "PIPELINE", functions = ["createOrder", "notify"], code = file("${path.module}/pipeline.js") }
  }

  cache         = { create = true }
  custom_domain = { create = true, domain_name = "api.orders.example.com", certificate_arn = module.certificate.arn }
  alarms        = { create = true, sns_topic_arn = module.alerts.arn }
}
```

See `examples/complete` for the full file with its schema and resolver code.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name and the `Application` tag. Letters, digits and `_ + = . @ -`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the rendered name `<application>-<environment>-<name>` (at most 180 characters). Letters, digits and `_ + = . @ -`. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed KMS key ARN (ARN only) that encrypts the log group. | `string` | **Required** | Yes |
| `schema` | SDL: exactly one of `definition` (text) or `file` (path). Non-empty, at most 1,048,576 characters. | `object({...})` | **Required** | Yes |
| `tags` | Additional tags; at most 46 distinct keys together with the 4 governance tags; no `aws:` prefix; unique ignoring case; no case variant of a governance key. Governance tags win. | `map(string)` | `{}` | No |
| `authentication` | Providers, first is the default mode (1 to 50). Fields: `type`; `cognito` (`user_pool_id`, `app_id_client_regex`, `default_action` ALLOW or DENY on the first entry only, default ALLOW); `oidc` (`issuer` https, `client_id`, `auth_ttl`, `iat_ttl` in ms); `lambda` (`function_arn`, `result_ttl_in_seconds` 0 to 3600 default 300, `identity_validation_expression`). | `list(object({...}))` | `[{ type = "AWS_IAM" }]` | No |
| `api` | `visibility` (PRIVATE, GLOBAL), `introspection_enabled`, `query_depth_limit` (0 to 75), `resolver_count_limit` (0 to 10000), `xray_enabled`. | `object({...})` | `{}` (PRIVATE, false, 0, 0, true) | No |
| `logging` | `field_log_level` (NONE, ERROR, INFO, DEBUG, ALL), `exclude_verbose_content`, `retention_in_days` (CloudWatch Logs values). | `object({...})` | `{}` (ERROR, true, 30) | No |
| `permissions_boundary_arn` | IAM policy ARN set as the boundary of every role the module creates. | `string` | `null` | No |
| `data_sources` | Map of data source name (`[_A-Za-z][_0-9A-Za-z]*`, at most 64) to `type` (AWS_LAMBDA, AMAZON_DYNAMODB, AMAZON_OPENSEARCH_SERVICE, HTTP, RELATIONAL_DATABASE, AMAZON_EVENTBRIDGE, NONE), `description` and the matching block: `lambda` (`function_arn`); `dynamodb` (`table_arn`, `index_names`, `read_only`, `use_caller_credentials`, `versioned`, `delta_sync` { `table_arn`, `base_table_ttl`, `delta_sync_table_ttl` }); `opensearch` (`domain_arn`, `endpoint`); `http` (`endpoint`, `iam_signing` { `signing_region`, `signing_service_name`, `actions`, `resource_arns` }); `rds` (`cluster_arn`, `secret_arn`, `secret_kms_key_arn`, `database_name`, `schema`); `eventbridge` (`event_bus_arn`). | `map(object({...}))` | `{}` | No |
| `functions` | Map of function name to `data_source` (a `data_sources` key), `description`, `code` (APPSYNC_JS) or `request_template` and `response_template` (VTL 2018-05-29), `max_batch_size` (0 to 2000). | `map(object({...}))` | `{}` | No |
| `resolvers` | Map of `<Type>.<field>` to `kind` (UNIT default, PIPELINE), `data_source` (UNIT), `functions` (PIPELINE, 1 to 10), `code` or `request_template` and `response_template`, `max_batch_size` (0 to 2000), `caching` { `ttl` 1 to 3600, `keys` at most 25 }. | `map(object({...}))` | `{}` | No |
| `cache` | `create`, `type` (SMALL, MEDIUM, LARGE, XLARGE, LARGE_2X, LARGE_4X, LARGE_8X, LARGE_12X), `caching_behavior` (PER_RESOLVER_CACHING, FULL_REQUEST_CACHING, OPERATION_LEVEL_CACHING), `ttl` (1 to 3600). | `object({...})` | `{}` (false, SMALL, PER_RESOLVER_CACHING, 300) | No |
| `custom_domain` | `create`, `domain_name`, `certificate_arn` (ACM, us-east-1), `description`. | `object({...})` | `{}` (false) | No |
| `alarms` | `create`, `sns_topic_arn`, `disabled` (keys to skip), `thresholds` (key to number). Keys: `server_errors`, `client_errors`, `latency`. | `object({...})` | `{}` (false) | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | GraphQL API ID. | No |
| `arn` | GraphQL API ARN (input for `network/waf` association and IAM policies). | No |
| `name` | GraphQL API name. | No |
| `kms_key_arn` | The caller's key ARN, echoed. Never null. | No |
| `endpoint` | GraphQL HTTPS endpoint (the `GRAPHQL` URI). | No |
| `uris` | Map with `GRAPHQL` and `REALTIME` endpoint URLs. | No |
| `role_arn` | Logging role ARN (key policy K3). | No |
| `data_source_role_arns` | Map of data source name to the role ARN the module created; `{}` when none. | No |
| `data_source_arns` | Map of data source name to data source ARN; `{}` when none. | No |
| `log_group_name` | `/aws/appsync/apis/<api id>`. | No |
| `log_group_arn` | Log group ARN without `:*`. | No |
| `alarm_arns` | Map of alarm key to ARN; `{}` when alarms are off. | No |
| `custom_domain` | `domain_name`, `appsync_domain_name` and `hosted_zone_id` for the DNS record; null when off. | No |

There is no `backup_plan_arn` (see Backup and recovery).

## Plan-time Validation

Each rule fails at plan with a message that names the value given and the allowed values
(standard 08 section 8.9). Each validation block has an `expect_failures` run in
`tests/unit.tftest.hcl`.

| Input | Rule |
| --- | --- |
| `application`, `name` | Non-empty, letters, digits and `_ + = . @ -`; rendered name at most 180 characters |
| `environment` | `dev`, `staging`, `prod` |
| `tags` | At most 46 keys including governance; character set and lengths; no `aws:`; unique ignoring case; no governance case variant |
| `kms_key_arn` | KMS key ARN (no key ID, alias or AWS managed key); key state, manager, spec, usage and account checked by the inline key check |
| `schema` | Exactly one of `definition` or `file`; not empty (a missing file fails too); at most 1,048,576 characters |
| `authentication` | 1 to 50 entries; type enum; config block matches type; API_KEY, AWS_IAM, AWS_LAMBDA once each, no duplicate pool or issuer; pool ID format; `default_action` only on the first entry; Lambda ARN and TTL 0 to 3600; OIDC issuer https and TTLs >= 0 |
| `api` | Visibility enum; depth 0 to 75 and resolver count 0 to 10000 (whole numbers) |
| `logging` | Level enum; retention value |
| `permissions_boundary_arn` | IAM policy ARN or null |
| `data_sources` | Name format; type enum; config block matches type; ARN pattern per type; https endpoints; `iam_signing` without `*` |
| `functions` | Name format; `data_source` is a key; code or both templates (templates optional for direct Lambda); sizes; batch size |
| `resolvers` | `<Type>.<field>` keys; kind enum; UNIT needs a known data source, PIPELINE 1 to 10 known functions; code or templates; sizes; batch size; caching needs `cache.create`, TTL 1 to 3600, at most 25 keys |
| `cache` | Type enum (current types only); behavior enum; TTL 1 to 3600 |
| `custom_domain` | Name and certificate required when on; domain pattern and length; ACM certificate in us-east-1 |
| `alarms` | Known keys in `thresholds` and `disabled`; SNS topic ARN |

Not checked at plan: that resolver keys exist in the schema, that templates or code compile, and
that a resolver's data source type suits its template. AppSync rejects these at apply.

## High availability

AppSync is a regional, managed service with no AZ or replica setting; the module has no `ha`
input. The HA control is the recovery path: re-apply the stack (the schema, resolvers and
configuration are code). For Regional failover, deploy the module in a second Region and route
with a custom domain and DNS failover; the second deployment is a separate API with its own ID.
Source: <https://docs.aws.amazon.com/appsync/latest/devguide/disaster-recovery-resiliency.html>

## Backup and recovery

Exempt (standard 03 section 3.2): AWS Backup does not list AppSync
(<https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html>) and the
API holds no data. Recovery is `terraform apply` from version control. Data lives in the data
source targets, which their own modules back up. API keys created outside Terraform are not
recoverable; create new ones after a rebuild. A recreated API gets a new ID and URIs, so clients
and DNS must be updated (use a custom domain to keep a stable name).

## Quotas and limits

From <https://docs.aws.amazon.com/general/latest/gr/appsync.html>:

| Limit | Value | Enforced at plan |
| --- | --- | --- |
| GraphQL APIs per Region | 50 (adjustable) | No |
| Authentication providers per API | 50 | Yes |
| API keys per API | 50 | No (module creates none) |
| Functions per pipeline resolver | 10 | Yes |
| Resolver, function code size (APPSYNC_JS) | 32 KB | Yes (32,768 characters) |
| Request or response mapping template size | 64 KB | Yes (65,536 characters) |
| Schema document size | 1 MB | Yes (1,048,576 characters) |
| Caching keys | 25 | Yes |
| Lambda batch size | 2,000 | Yes |
| Resolvers executed per request | 10,000 | Yes (`resolver_count_limit`) |
| Custom domain names per Region | 50 (adjustable) | No |
| Request execution time | 30 seconds | No |
| Rate of request tokens | 10,000 per second in large Regions, 5,000 elsewhere (adjustable) | No |
| Subscription payload | 240 KB | No |

Character counts approximate byte limits; a schema or template with multi-byte characters can pass
the plan check and still exceed the byte quota.

## Failure modes

| What fails | Terraform error? | What the module alarms on | Operator action |
| --- | --- | --- | --- |
| Key policy lacks K1 | Yes, at log group creation | | Add K1, apply again |
| Logging role not yet assumable (IAM eventual consistency) | Possibly | | Apply again |
| Data source role missing an action, target policy blocks it | No; resolver errors | `server_errors` | Check the log group; widen the data source block (for example `read_only = false`) |
| Lambda authorizer without `appsync.amazonaws.com` invoke permission | No; 401 on every request | `client_errors` | Add the permission in the Lambda module (`source_arn` = `arn` output) |
| Expired API key | No; 401 | `client_errors` | Rotate the key |
| Throttling (request tokens) | No; 4XX | `client_errors`, `latency` | Raise the quota, add caching, reduce query cost |
| Schema or resolver error | Yes, at apply | | Fix the SDL or the resolver |
| Visibility change | Plan shows replacement | | Expect a new API ID and URIs |

## Integrations

| Integration | What the caller provides |
| --- | --- |
| Lambda data source or authorizer | The function ARN (`lambda` module `arn`). For an authorizer, the Lambda module grants `lambda:InvokeFunction` to `appsync.amazonaws.com` with `source_arn` = this module's `arn`. |
| DynamoDB | The table ARN; list GSIs and LSIs the resolvers query in `index_names`. A table encrypted with a customer managed key needs the DynamoDB key policy statement that allows use through DynamoDB (`kms:ViaService`). |
| OpenSearch | The domain ARN and endpoint; the domain access policy (or fine-grained access mapping) must allow the data source role from `data_source_role_arns`. |
| Aurora | The cluster ARN (Data API enabled) and the credentials secret ARN; set `secret_kms_key_arn` when the secret uses a customer managed key, and allow the role in that key's policy. |
| Cognito, OIDC | The user pool ID (the Region is taken from it) or the issuer URL. |
| WAF | `network/waf` associates its web ACL with this module's `arn`. |
| Custom domain | An ACM certificate in us-east-1; a DNS alias or CNAME to `custom_domain.appsync_domain_name`. |
| Private API | A `com.amazonaws.<region>.appsync-api` interface VPC endpoint in the caller's VPC. |
| Deployer IAM | The AppSync create, get, update, delete and tag actions for the resources above, `iam:PassRole` on `role_arn` and every `data_source_role_arns` value, and the IAM and Logs actions of the child modules. |

## Deviations from the standard

| Standard | Rule | This module | Reason |
| --- | --- | --- | --- |
| 03 section 3.3 | `kms_key_arn` accepts the key ARN or key ID | ARN only | CloudWatch Logs takes only the key ARN |
| 03 section 3.3 | Every resource that supports encryption at rest uses `kms_key_arn` | The API cache is encrypted by AWS, not with the caller's key | `CreateApiCache` has no key parameter; AWS always encrypts new caches at rest and in transit and the flags are deprecated (<https://docs.aws.amazon.com/appsync/latest/devguide/enabling-caching.html>) |
| 12 | Names are rendered from `application`, `environment`, `name` | Data source and function names are the caller's map keys; the log group name is fixed by AppSync | AppSync names allow only `[_A-Za-z][_0-9A-Za-z]*`, so the hyphenated rendered name cannot be used; AppSync writes only to `/aws/appsync/apis/<api id>` |
| 06 Secrets | Use `_wo` arguments for secrets | No API keys are created | Provider 6.75.0 has no write-only argument for `aws_appsync_api_key` |

## Known caveats

- **Schema drift.** The provider does not detect drift in `schema`; console changes are not
  reverted until the schema input changes.
- **Log group ordering.** The log group is created right after the API. If AppSync received
  traffic in between it could not create the group (the logging role has no
  `logs:CreateLogGroup`), so those first log events are dropped. Whether AppSync needs
  `logs:CreateLogGroup` when the group already exists is not yet confirmed in a sandbox.
- **Trust conditions.** Roles use `aws:SourceAccount` only. An `aws:SourceArn` condition on the
  API ARN would create a dependency cycle for the logging role, and AppSync's support for it was
  not confirmed.
- **Private APIs.** Whether a `PRIVATE` API accepts a custom domain was not confirmed in the AWS
  docs read for this module.
- **Validated against** `hashicorp/aws` 6.75.0. INFO and DEBUG log levels and
  `OPERATION_LEVEL_CACHING` come from the AppSync API reference; the provider does not restrict
  these values.

## Tests

- `tests/unit.tftest.hcl`: `mock_provider "aws"` only (no AWS calls). Apply runs (mocked) for
  defaults, tags, environment as a label, alarms, schema from a file, every authentication mode,
  API and logging settings, every data source type with its generated policy (no `*` action, only
  the README-named resource wildcards), unit and pipeline resolvers with the cache, and the
  custom domain. One `expect_failures` run per validation block and per key postcondition.
  The permissions boundary reaching each role is not assertable from the root module (the role
  resource is inside `security/iam/role`); it is passed through unchanged in `iam.tf`.
- Not yet written: `tests/sandbox/integration.tftest.hcl` (log group ordering, K1 wildcard
  statement, `aws:SourceArn` support, private API with a custom domain).

## AWS references

- API reference (CreateGraphqlApi, LogConfig, CreateDataSource, CreateResolver, CreateFunction,
  CreateApiCache, CreateApiKey, CreateDomainName):
  <https://docs.aws.amazon.com/appsync/latest/APIReference/>
- Authorization modes: <https://docs.aws.amazon.com/appsync/latest/devguide/security-authz.html>
- Monitoring, logging and metrics: <https://docs.aws.amazon.com/appsync/latest/devguide/monitoring.html>
- Private APIs: <https://docs.aws.amazon.com/appsync/latest/devguide/using-private-apis.html>
- Caching: <https://docs.aws.amazon.com/appsync/latest/devguide/enabling-caching.html>
- Custom domains: <https://docs.aws.amazon.com/appsync/latest/devguide/custom-domain-name.html>
- Security best practices: <https://docs.aws.amazon.com/appsync/latest/devguide/best-practices.html>
- Resilience: <https://docs.aws.amazon.com/appsync/latest/devguide/disaster-recovery-resiliency.html>
- Quotas: <https://docs.aws.amazon.com/general/latest/gr/appsync.html>
- Encrypt log data with AWS KMS: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html>
- Provider docs (v6.75.0): `website/docs/r/appsync_graphql_api.html.markdown`,
  `appsync_datasource`, `appsync_resolver`, `appsync_function`, `appsync_api_cache`,
  `appsync_api_key`, `appsync_domain_name`, `appsync_domain_name_api_association`
