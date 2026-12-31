# AWS API Gateway REST Module

Makes a web API that calls your Lambda functions, HTTP backends, private load balancers or AWS services such as SQS. You write the
routes in a simple list, or bring your own OpenAPI document. One call makes one API with one stage, its permissions, and if you want
its domain, limits, logs and alarms.

With only the required inputs and one route you get a private API that only your VPC endpoints reach, with TLS 1.2 or newer.
**Who may call a route is always written in your code:** a route without `authorizer` fails at plan.

> **For an API on the internet set `endpoint = { type = "REGIONAL" }`.** Everybody can then reach a route with `authorizer = "none"`.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each API that must be private or needs WAF, API keys, a cache or checks of requests |
| Price while idle | None. `cache` by the hour, and a private API needs an interface endpoint, by the hour |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `functions[*].arn` | `compute/lambda` `alias_arn` | Your code behind the routes |
| `routes[*].sqs.queue_arn` | `integration/sqs` `arn` | Puts a request in a queue, without code |
| `routes[*].sqs.kms_key_arn` | `security/kms` `arn` | Writes to the encrypted queue |
| `routes[*].http.load_balancer_arn` | `network/load-balancer` `arn` | An app in your VPC, such as on ECS |
| `authorizers[*].cognito.user_pool_arns` | `security/cognito` `arn` | Users of Cognito |
| `endpoint.vpc_endpoints[*]` | `network/vpc-endpoint` `ids` | The only way to a private API |
| `vpc_links[*].subnet_ids` | `network/vpc` `subnet_ids` | The private way into the VPC |
| `vpc_links[*].security_group_ids` | `network/security-group` `id` | Where the API may connect to |
| `domain.certificate_arn` | `security/acm` `arn` | HTTPS with your name |
| `web_acl.arn` | `network/waf` `arn` | Blocks attacks on a public API |
| `access_logs.firehose.arn` | `analytics/firehose` `arn` | The log to another tool. Set `stream_name = "amazon-apigateway-..."` there: AWS wants this start |
| `domain.ownership_certificate_arn` | `security/acm` `arn` | A public certificate, when yours is imported or private |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the logs |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `domain_target` | `network/route53/zone` `records[*].alias.name` |
| `domain_zone_id` | `network/route53/zone` `records[*].alias.zone_id` |
| `stage_arn` | `network/waf` `association_arns` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `access_logs.create` | `true` | `true` | `true` | `true` |
| `access_logs.retention_in_days` | `3` | `14` | `30` | `90` |
| `detailed_metrics` | `false` | `false` | `false` | `false` |
| `xray_tracing` | `false` | `true` | `true` | `true` |
| `alarms.create` | `false` | `true` | `true` | `true` |

Private or public, routes, authorizers and the web ACL are the same in every environment. A low `throttling` in dev limits the cost of a loop. `cache` and `detailed_metrics` only when somebody asks for them, because both are paid. `canary` in prod.

## Architecture & Managed Resources

```mermaid
flowchart LR
  caller[Callers] --> waf[web_acl] --> stage[Stage]
  dns[Route 53] -->|domain_target| domain[Domain] -->|base_path, rules| stage
  plans[usage_plans] --> stage
  stage --> routes[routes or openapi]
  auth[authorizers] --> routes
  routes -->|function| lambda[Lambda]
  routes -->|http| web[HTTP backend]
  routes -->|http with vpc_link| lb[Load balancer in your VPC]
  routes -->|sqs, step_functions, event_bus, aws_service| role[security/iam/role] --> services[AWS services]
  stage --> logs[observability/cloudwatch/log-group]
  stage --> alarms[observability/cloudwatch/alarm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_api_gateway_rest_api.this` | Always | `routes` or `openapi`, `endpoint` |
| `aws_api_gateway_deployment.this`, `aws_api_gateway_stage.this` | Always | `stage_name`, `stage_variables`, `cache` |
| `aws_api_gateway_deployment.canary[0]` | With `canary` | `canary` |
| `aws_lambda_permission.this["<label>"]` | One for each function | `functions` |
| `aws_apigatewayv2_vpc_link.this["<label>"]` | One for each new link | `vpc_links` |
| `module.role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | When a route calls an AWS service | `role`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_api_gateway_rest_api_policy.this` | Always. Without `access` it lets everybody reach the routes without `iam` | `access`, `endpoint` |
| `aws_api_gateway_method_settings.stage`, `.this["<route>"]` | Always, and one for each route with its own `throttling` or `cache_seconds` | `throttling`, `execution_logs`, `detailed_metrics`, `routes` |
| `aws_api_gateway_domain_name.this[0]` | With `domain`, unless `create = false` | `domain` |
| `aws_api_gateway_base_path_mapping.this[0]` | With `domain`, unless it has only `rules` | `domain.base_path` |
| `aws_apigatewayv2_routing_rule.this["<label>"]` | One for each rule | `domain.rules` |
| `aws_api_gateway_domain_name_access_association.this["<label>"]` | One for each VPC endpoint of a private domain | `endpoint.vpc_endpoints` |
| `aws_api_gateway_usage_plan.this["<label>"]` | One for each plan | `usage_plans` |
| `aws_cloudcontrolapi_resource.usage_plan_key["<plan>/<label>"]` | One for each API key | `usage_plans[*].api_key_ids` |
| `aws_api_gateway_documentation_version.this[0]` | When asked | `documentation` |
| `aws_api_gateway_client_certificate.this[0]` | When asked | `backend_certificate` |
| `aws_wafv2_web_acl_association.this[0]` | When asked | `web_acl` |
| `module.access_log_group[0]`, `module.canary_access_log_group[0]`, `module.execution_log_group[0]` ([`log-group`](../../../observability/cloudwatch/log-group/README.md)) | When asked | `access_logs`, `execution_logs` |
| `module.execution_log_delivery[0]` ([`export`](../../../observability/cloudwatch/export/README.md)) | With `execution_logs` | `execution_logs` |
| `module.alarms` ([`alarm`](../../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |

`depends_on` makes the policy exist before the API is published, because AWS refuses a private API without one. It also turns the
logging of the stage on before the log delivery, which AWS asks for.

### REST or HTTP

API Gateway has two kinds of web APIs. Neither one replaces the other.

| You need | REST (this module) | HTTP ([`api-gateway/http`](../http/README.md)) |
| --- | --- | --- |
| A simple API in front of Lambda, at a lower price | Works | **Better** |
| Only from your own network (`PRIVATE`) | Yes | No |
| AWS WAF, a resource policy | Yes | No |
| API keys and limits for each customer | Yes | No |
| Check of the request with a model, other answers for errors | Yes | No |
| Cache, canary, execution logs, X-Ray | Yes | No |
| Streamed answers | Yes | No |
| JWT, Lambda and IAM as sign-in, own domain, mutual TLS | Yes | Yes |
| Private Cloud Map services | No | Yes |

### Choosing inputs

| You need | Use |
| --- | --- |
| A function behind a path | `functions` and `function` in the route |
| All paths in one function | The route `ANY /{proxy+}`, and `ANY /` for the root |
| A load balancer in your VPC | `vpc_links`, and `http` with `vpc_link` and `load_balancer_arn` |
| A request that waits in a queue | `sqs` in the route |
| Sign-in with Cognito, Okta, Entra ID or Auth0 | An authorizer with `jwt` |
| Calls from other AWS roles | `authorizer = "iam"` and the output `invoke_policy_json`, and `access.principals` for other accounts |
| Calls from a web page of another address | `cors` |
| Limits for each customer | `usage_plans` and `api_key_required` |
| Something that `routes` cannot say | `openapi` |

### Routes

The key is `<METHOD> <path>`. A part such as `{id}` takes one value, and `{proxy+}` at the end takes the whole rest. Every route has
`authorizer` and exactly one target:

| Target | What happens | Caller gets |
| --- | --- | --- |
| `function` | Calls the Lambda function, with the whole request | What the function returns |
| `http` | Passes the request on. `{id}` in `url` takes the value of the path | What the backend returns |
| `sqs` | Puts the JSON body in the queue. A FIFO queue needs `message_group_id`, a text or for example `$input.params('customer')` | 202 and a request ID |
| `step_functions` | Starts the state machine with the body. `wait = true` waits for the result, only with an Express state machine | 202 and a request ID, or 200 and the result |
| `event_bus` | Sends the body as an event | 202 and a request ID |
| `aws_service` | Calls any other service that answers JSON, such as DynamoDB, by `action` or `path`. For files from S3 use `openapi` | The answer, or your own `responses` |
| `mock` | Answers without a backend | `status` and `body` |

- **Errors of an AWS service** become 500 with a general message, so that nothing about your account leaves the API.
- `aws_service.responses` is a pattern for the status of the service, such as `404` or `4\\d{2}`, to your answer.
- `parameters`: `true` refuses requests without it. `body_model` refuses a body that does not fit the schema, whatever `Content-Type` the caller names. Both answer 400.
- Values in `headers` are mappings of API Gateway: a fixed text needs single quotes, such as `"'shop'"`. Others start with `method.request.`,
  `context.` or `stageVariables.`
- `throttling = { rate, burst }` gives one route its own limit.
- **Variables in paths:** use the same `{name}` at the same place, such as `/orders/{id}` and `/orders/{id}/items`. The plan refuses other names.
- `stream = true` sends the answer in pieces, for up to 15 minutes. The function must use the
  [format for streaming](https://docs.aws.amazon.com/apigateway/latest/developerguide/response-transfer-mode-lambda.html).
- `timeout_seconds` above 29 without `stream` needs a higher quota of AWS first.
- A name for AI agents: `operation_name`. AgentCore Gateway uses it as the name of the tool.

### Your own OpenAPI document

`openapi` takes JSON or YAML, OpenAPI 3.0 or Swagger 2.0, with the
[extensions of API Gateway](https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-swagger-extensions.html).

- It replaces `routes`, `authorizers`, `models`, `cors` and `vpc_links`. All other inputs work as before, but limits and the cache for single routes
  need `routes`.
- Name each function in `functions` too, or API Gateway may not call it. A role for AWS services comes from you.
- **Check the `security` of every operation yourself:** the module cannot see an open route there. AWS ignores a `security` for the whole
  document.
- For a `PRIVATE` API, also put `x-amazon-apigateway-endpoint-configuration` with your VPC endpoints in `servers`. Without it their DNS
  names can be gone for a moment at each change.

### Authorizers

| Kind | For | Good to know |
| --- | --- | --- |
| `jwt` | Tokens of any OpenID Connect provider, also Cognito | **Best choice for users.** No code. Names the app clients in `audiences`. The provider must be reachable from the internet. New in November 2026 |
| `cognito` | Cognito user pools, all their app clients | Without `scopes` it takes ID tokens, with `scopes` access tokens |
| `lambda` | Own logic, other tokens | Called for each request. `cache_seconds` keeps its answer **for all routes with the same token**: then it must return a policy for the whole API |
| `iam` | Roles and users of AWS | No entry in `authorizers`. Give the caller the output `invoke_policy_json` |
| `none` | Everybody | Your visible choice |

- `issuer` must be the same text as `iss` in the token, also the `/` at the end.
- An API key is no sign-in. Use it together with an authorizer.
- The resource policy asks again after `cognito`: `access` already allows it.

### Versions and canary

AWS shows a change to callers only after a deployment. The module makes one exactly when the output `version` changes: with another route,
model, authorizer, answer, policy, file type or endpoint. Tags, limits, logs and the domain do not make a new one.

To try a change with some of the requests:

1. Note the output `version`, before your change.
2. Change the API, and set `canary = { percent_traffic = 10, stable_version = "<the noted version>" }` in the same apply.
3. **Good:** remove `canary`. Everybody gets the new version. **Bad:** take back your change and remove `canary`.

Lambda is not part of the version: use an alias, and its own canary, for a change of code.

### Domain

- Make the certificate in ACM, in the Region of the API. `EDGE` needs it in `us-east-1`.
- The module makes no DNS record. Make an alias record with the outputs `domain_target` and `domain_zone_id`.
- **The address of AWS goes off with a domain**, so that nobody goes around it. `domain.keep_default_endpoint = true` keeps it. AgentCore Gateway
  needs it.
- **Several APIs on one domain:** the first call makes it. The others set `create = false`, and each has its own `base_path`.
- `rules` choose by path and up to two headers. They can have more path segments, such as `v1/orders`. A call that makes the domain for the
  rules of other calls sets `other_routing_rules = true`.
- To share one domain between a REST and an HTTP API, let the call of [`api-gateway/http`](../http/README.md) make it. The REST call sets
  `create = false` and `base_path`, without `rules`. A domain made by `api-gateway/rest` takes no HTTP API.
- A header in `rules` cannot be one that AWS keeps, such as `Authorization` or `Origin`, and its value can have `*` only at the start and end.
- `mutual_tls` works only with the AWS policy `TLS_1_2`, and the module then sets it. A certificate that you imported, or of a private CA,
  also needs `ownership_certificate_arn`. After a change of the truststore file, set the new `truststore_version`.

### TLS

| `endpoint.security_policy` | Allows |
| --- | --- |
| `null` (default) | TLS 1.2 and 1.3 with the strongest ciphers: `SecurityPolicy_TLS13_1_2_PFS_PQ_2025_09`, with `EDGE` `SecurityPolicy_TLS12_PFS_2025_EDGE` |
| `SecurityPolicy_TLS13_1_3_2025_09`, with `EDGE` `SecurityPolicy_TLS13_2025_EDGE` | Only TLS 1.3. Old clients fail |
| `..._FIPS_...` | For rules of the US government |
| `SecurityPolicy_TLS13_1_2_2021_06`, `SecurityPolicy_TLS13_1_2_PQ_2025_09`, with `EDGE` `SecurityPolicy_TLS12_2018_EDGE` | TLS 1.2 also with older ciphers |

- AWS would take TLS 1.0 when nothing is set. The plan refuses it.
- `strict = true` refuses a request whose Host header is not the name of the TLS connection. Set `false` when callers of a private API set
  the Host header themselves. **Going from strict to not strict makes the API unreachable for about 15 minutes.**

### Private API

1. Make an interface endpoint for `execute-api` in your VPC, with private DNS.
2. Set `endpoint = { vpc_endpoints = { main = "<ID>" } }`. `PRIVATE` is the default type. The policy lets only these in.
3. With `domain`, the module connects the domain with your endpoints. Make a private DNS record to the endpoint yourself.

With private DNS on, the VPC cannot reach the AWS address of a public API any more. Those need an own domain.

### Limits, cache and API keys

- `throttling` is off by default. Then only the limit of the account counts, and **one busy API can use it up for all others**. Set it
  for an API on the internet: `throttling = { rate = 100, burst = 200 }` is 100 requests a second and 200 at once for each route. A route
  can have its own. AWS counts roughly, so it is no exact cap.
- `cache` costs money for each hour, also without requests. Only routes with `cache_seconds` use it.
- **The cache does not know who asks.** For a route with personal data, put the header that names the caller, such as
  `header.Authorization`, in `parameters` and `cache_key_parameters`, or do not cache it.
- A usage plan needs keys that you make by hand, because Terraform would store their value:

```bash
aws apigateway create-api-key --name acme --enabled --query id
```

  Put this ID in `api_key_ids`, and read the value in the console. The usual Terraform resource for this connection
  (`aws_api_gateway_usage_plan_key`) also writes the value into the state, so the module uses the Cloud Control API. Terraform then also
  needs `cloudformation:CreateResource`, `GetResource`, `DeleteResource`, `GetResourceRequestStatus` and `DescribeType`.

### Plans

REST APIs have no plans. You pay for each million requests, and for the data that leaves AWS, except with a private API. Extra cost only comes with the interface
endpoint of a private API, `cache`, `xray_tracing`, `detailed_metrics`, logs, alarms, `web_acl` and streaming. See [prices](https://aws.amazon.com/api-gateway/pricing/).

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `access.principals` or `organization_ids` for routes with `iam`; the other account must also give its role `invoke_policy_json`. A private API: `access.vpc_endpoint_ids`, and share `domain_arn` with [`security/ram`](../../../security/ram/README.md). Functions and user pools of other accounts work by their ARN, see `functions` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS. Call the module in each Region, and choose with a health check in Route 53 |

Load balancers, VPC links and the domain must be in the account and Region of the API. A function can be in another Region.

### Key policy

Only for log groups. The key must allow `logs.<region>.amazonaws.com` for the log groups `/aws/vendedlogs/api-gateway/<name>/rest-access*` and
`/aws/vendedlogs/api-gateway/<name>/rest-execution`. The [complete example](examples/main.tf) has the statement.

For `sqs.kms_key_arn` the default policy of `security/kms` is enough: the role gets the right to use the key.

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_api_gateway_rest_api` | `body` | `routes`, `authorizers`, `models`, `cors`, `gateway_responses`, or `openapi` |
| | `api_key_source`, `binary_media_types`, `description` | Same names |
| | `minimum_compression_size` | `compress_above_bytes` |
| | `disable_execute_api_endpoint` | `domain.keep_default_endpoint` |
| | `endpoint_configuration`, `security_policy`, `endpoint_access_mode` | `endpoint` |
| | `put_rest_api_mode` | Always `overwrite`, so that removed routes go |
| | `policy` | Not used: `aws_api_gateway_rest_api_policy` |
| | `parameters`, `fail_on_warnings` | Not used: the defaults are right |
| `aws_api_gateway_rest_api_policy` | `policy` | `access` |
| `aws_api_gateway_deployment` | `triggers` | The output `version`, `canary.stable_version` |
| | `variables` | Not used: `stage_variables` |
| `aws_api_gateway_stage` | `stage_name`, `variables` | `stage_name`, `stage_variables` |
| | `description` | Not used: always the same text |
| | `access_log_settings`, `xray_tracing_enabled`, `documentation_version`, `client_certificate_id`, `canary_settings` | `access_logs`, `xray_tracing`, `documentation`, `backend_certificate`, `canary` |
| | `cache_cluster_enabled`, `cache_cluster_size` | `cache` |
| `aws_api_gateway_method_settings` | `settings` | `throttling`, `routes[*].throttling`, `routes[*].cache_seconds`, `execution_logs`, `detailed_metrics`. The cache is always encrypted, and callers cannot empty it |
| `aws_api_gateway_domain_name` | `domain_name`, `certificate_arn`, `regional_certificate_arn`, `ownership_verification_certificate_arn`, `mutual_tls_authentication`, `routing_mode`, `policy` | `domain`, `access` |
| | `endpoint_configuration`, `security_policy`, `endpoint_access_mode` | `endpoint` |
| | `certificate_body`, `certificate_chain`, `certificate_private_key`, `certificate_name`, `regional_certificate_name` | Not used: the private key would be in the state. Use ACM |
| `aws_api_gateway_base_path_mapping`, `aws_apigatewayv2_routing_rule`, `aws_api_gateway_domain_name_access_association` | All | `domain`, `endpoint.vpc_endpoints` |
| `aws_apigatewayv2_vpc_link` | All | `vpc_links` |
| `aws_api_gateway_usage_plan` | All but the next two | `usage_plans` |
| | `api_stages.throttle` | Not used: `throttling` of the route |
| | `product_code` | Not used: only for sellers on AWS Marketplace |
| `aws_cloudcontrolapi_resource` | `type_version_id`, `role_arn`, `schema` | Not used: AWS takes its current version of the type, and the role that runs Terraform makes the resource |
| `aws_api_gateway_documentation_version`, `aws_api_gateway_client_certificate` | All | `documentation`, `backend_certificate` |
| All | `region`, `timeouts` | Not inputs: the Region of the provider, and the defaults |

### Not covered

| Left out | Reason |
| --- | --- |
| `aws_api_gateway_resource`, `_method`, `_method_response`, `_integration`, `_integration_response`, `_authorizer`, `_model`, `_request_validator`, `_gateway_response`, `_documentation_part` | **The OpenAPI document covers them.** Used together, each import would undo them |
| `aws_api_gateway_rest_api_put` | The same import as `body`, for an API that somebody else made |
| `aws_api_gateway_api_key`, `aws_api_gateway_usage_plan_key` | They write the value of the key into the state |
| `aws_api_gateway_vpc_link` | AWS calls it legacy and advises against new ones. VPC link V2 reaches Application and Network Load Balancers |
| `aws_api_gateway_account` | Once for each account and Region: [`account-settings/api-gateway`](../../../account-settings/api-gateway/README.md) |
| Lambda authorizers of the kind `TOKEN`, Lambda without proxy, backends without a check of their certificate | Rare. Use `openapi` |
| More than one stage | Call the module for each environment, so that a change can be tested first |
| `EDGE` as the default | The default is `PRIVATE`. For the internet, `REGIONAL` with your own CloudFront gives you more control |

### What this module cannot set

The Terraform provider cannot do this (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Portals and API Portal | Console | Pages where customers find and try your API |
| Make `binary_media_types` empty again | `aws apigateway update-rest-api --rest-api-id <id> --patch-operations op=remove,path=/binaryMediaTypes/image~1png`, then apply | Also needed after you leave out the input |
| Routing rules for a private domain, and a rule without a condition | Console or `aws apigatewayv2 create-routing-rule` | Use `base_path` |
| `managementPolicy` of a private domain | `security/ram` with `domain_arn` | |
| Empty the cache | `aws apigateway flush-stage-cache --rest-api-id <id> --stage-name live` | After a wrong answer was cached |

### What Terraform does not show

- **Changes to routes in the console.** The provider does not read them back. They stay until your next change of the API.
- Requests that the limits of your account refuse, which all APIs of the Region share.
- The end of a certificate for mutual TLS or of your ACM certificates.

## Security & Compliance Guardrails

- **No route is open by accident.** `authorizer` has no default.
- **Only this API can call your functions**, and the role can do only what the routes need. `aws_service` refuses `*`.
- **The policy does not open routes with `iam`.** Callers without an IAM identity reach only the other routes. A role of another account
  needs an entry in `access` and its own permission.
- **List only other accounts in `access.principals`.** A role of the same account there may call without a permission of its own.
- **Callers never see errors of AWS**, only a general message.
- **`trusted_services` has no condition for the account:** API Gateway does not send `aws:SourceArn` or `aws:SourceAccount` when it takes on
  a role, and AWS says not to use them there.
- Never put a secret in `stage_variables`, `headers` or a template.

| Skipped scanner rule | Where | Reason |
| --- | --- | --- |
| `AWS-0001` access logs, `AWS-0003` X-Ray | `aws_api_gateway_stage.this` | Both are inputs, and off by default because they cost money and logs are off in every module |
| `AWS-0190` cache | `aws_api_gateway_method_settings` | A cache costs money for each hour and can show one caller the data of another. It is a choice for each route |

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none. A destroy removes the API at once, and a new one has another default address. Your own domain keeps the address |
| Backup and recovery | Nothing to back up: the code is the copy. To go back, apply the old code |
| KMS encryption | Your key for the log groups by default, `aws_key` as a choice. AWS encrypts the API and the cache with its own key, without a choice |
| Encryption in transit | TLS 1.2 or newer, always. Backends on the internet need `https://`, and API Gateway checks their certificate |
| Logs | Access logs and execution logs, off by default, 3 days, with your key |
| Alarms and alerts | Five alarms, off by default. API Gateway sends no events of its own |
| IAM | One role when a route needs it, with your policies and boundary, or your own role |
| Public access | Off. `endpoint.type` with `REGIONAL` or `EDGE` turns it on. `authorizer`, `access` and `web_acl` limit it |
| High availability | More than one zone, managed by AWS. A second Region is a second call |
| Secrets | None. API keys are taken by their ID, and certificates by their ARN |
| Cost | You pay for requests. Everything with a fixed price is off by default, see [Plans](#plans) |

### Logs

**First call [`account-settings/api-gateway`](../../../account-settings/api-gateway/README.md) once in the account and Region.** Without it,
AWS refuses logs in CloudWatch. Without logs, this module does not need it.

| | Access logs | Execution logs |
| --- | --- | --- |
| Shows | One line for each request | Every step, to find an error |
| Log group | `/aws/vendedlogs/api-gateway/<name>/rest-access` | `/aws/vendedlogs/api-gateway/<name>/rest-execution` |
| Other target | `firehose` | Not built |

- Execution logs go through a delivery of CloudWatch Logs to your own log group. AWS otherwise writes them to a group that has no key and
  never ends: `API-Gateway-Execution-Logs_<id>/<stage>`. **It can still appear** for a moment, when you turn the logs on or off, or for a canary.
  Delete it by hand.
- **A canary has its own access logs:** AWS adds `/Canary` to the name of the log group. The module makes this group too, with your key and end date,
  and removes it with `canary`. If it is there again later without a key, delete it by hand.
- `full_messages` writes whole requests and answers. Do not use it with real customers.

### Alarms

Off by default. The names are `<application>-<environment>-<name>-rest-<key>`.

| Key | Fires when | Default |
| --- | --- | --- |
| `server_errors` | This part of the requests gets a 5xx, for 3 minutes | 0.05 |
| `client_errors` | This part of the requests gets a 4xx, for 5 minutes | 0.05 |
| `latency` | One in ten requests takes at least so many milliseconds, for 5 minutes | 2500 |
| `integration_latency` | The same, only for your code | 2000 |
| `few_requests` | Fewer requests in each minute, for 10 minutes | Only with a threshold |

The defaults are the ones that AWS recommends. AWS counts by the name of the API, so give each REST API its own `name`.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and REST APIs were on none of the AWS maintenance, sunset or shutdown lists.

Not confirmed without AWS:

- that AWS accepts every part of the document that the module writes, above all routes with an authorizer and an API key together
- the name under which AWS stores the settings of a route with several parts. AWS documents three forms, and the provider looks for only one,
  so a route with its own `throttling` could show a change at every plan
- that AWS takes `$default` as a content type in the document. The module uses it so that nobody goes around `body_model` with another type
- that a policy with `aws:PrincipalArn` as a `Null` condition works with every kind of authorizer. The policy has it only with
  a route with `iam`, or with `openapi`
- that a canary can be removed and its version published in one step, as the provider does it
- if the policy of a private domain shows a change at every plan, because AWS may write `execute-api:/*` in another way
- the new TLS policies in the China and GovCloud partitions

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Three APIs of a shop. All IDs and ARNs are placeholders.

1. `orders` is public, with every kind of route and authorizer, its own domain, limits for partners, logs and alarms.
2. `prices` is private, and written as an OpenAPI document.
3. `parcels` uses a role of your own, and sends one request in ten to a new version. **Leave `canary` out of the first apply**, then put the noted output
   `version` in place of the invented one.

Before the first apply: call `account-settings/api-gateway`, make the API key by hand, and let the other account allow the call of its
function `shared-check`. The policy `platform-boundary` must exist.

These cannot be combined: `routes` with `openapi`, `PRIVATE` with `rules` or `mutual_tls`, `mutual_tls` with `keep_default_endpoint`, `stream` with
`cache_seconds`, and an own `role` with `managed_policy_arns` or `permissions_boundary_arn`. `canary` needs a version that is already published.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 45 characters. One name for each REST API | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `description` | What the API does | `string` | `"REST API"` | No |
| `routes` | `<METHOD> <path>` to `{ authorizer, <one target>, scopes, api_key_required, operation_name, description, parameters, body_model, cache_key_parameters, cache_seconds, throttling = { rate, burst }, timeout_seconds, stream }`, see [Routes](#routes). Needed without `openapi` | `map(object({...}))` | `{}` | No |
| `openapi` | Your own document in place of `routes`, see [Your own OpenAPI document](#your-own-openapi-document) | `string` | `null` | No |
| `functions` | Label to `{ arn, create_permission = true }` | `map(object({...}))` | `{}` | No |
| `authorizers` | Label to one of `jwt = { issuers = [{ issuer, audiences, claims }], algorithms, header }`, `cognito = { user_pool_arns, header }`, `lambda = { function, sources, cache_seconds = 0 }`, see [Authorizers](#authorizers) | `map(object({...}))` | `{}` | No |
| `models` | Name to a JSON schema as text, for `body_model` | `map(string)` | `{}` | No |
| `vpc_links` | Label to `{ subnet_ids, security_group_ids }` or `{ existing = { id } }` | `map(object({...}))` | `{}` | No |
| `cors` | `{ allow_origins, allow_headers, allow_credentials = false, max_age_seconds = 3600 }`. A function or HTTP backend must send `Access-Control-Allow-Origin` itself. With several origins, errors of API Gateway have no header | `object({...})` | `null` | No |
| `gateway_responses` | Type of error to `{ status, headers, template }` | `map(object({...}))` | `{}` | No |
| `endpoint` | `{ type = "PRIVATE", vpc_endpoints = {}, ip_address_type = "dualstack", security_policy = null, strict = true }`. `PRIVATE` needs `vpc_endpoints`; `REGIONAL` and `EDGE` are open to the internet. See [TLS](#tls) and [Private API](#private-api) | `object({...})` | `**Required**` | Yes |
| `access` | `{ principals = [], organization_ids = [], ip_ranges = [], vpc_endpoint_ids = [], policy = { json } }` | `object({...})` | `{}` | No |
| `domain` | `{ name, create = true, id, certificate_arn, ownership_certificate_arn, base_path, keep_default_endpoint = false, other_routing_rules = false, rules, mutual_tls }`, see [Domain](#domain) | `object({...})` | `null` | No |
| `stage_name` | Name of the stage, a part of the AWS address | `string` | `"live"` | No |
| `stage_variables` | Values for templates and URLs. No secrets | `map(string)` | `{}` | No |
| `canary` | `{ percent_traffic, stable_version, variables = {} }`, see [Versions and canary](#versions-and-canary) | `object({...})` | `null` | No |
| `throttling` | `{ rate, burst }`: requests a second and at once, for each route. `null` is no limit | `object({...})` | `null` | No |
| `cache` | `{ size = "0.5" }` in GB. **Costs money for each hour** | `object({...})` | `null` | No |
| `usage_plans` | Label to `{ description, rate, burst, quota = { limit, period, offset = 0 }, api_key_ids = {} }` | `map(object({...}))` | `{}` | No |
| `api_key_source` | `HEADER` or `AUTHORIZER` | `string` | `"HEADER"` | No |
| `binary_media_types` | Content types that are files, such as `image/png` | `list(string)` | `[]` | No |
| `compress_above_bytes` | Compress answers from this size on | `number` | `null` | No |
| `documentation` | `{ version, description }` | `object({...})` | `null` | No |
| `backend_certificate` | `{ create = false, existing = { arn } }` | `object({...})` | `{}` | No |
| `web_acl` | `{ arn }` of a Regional web ACL of WAFv2, also with `EDGE` | `object({...})` | `null` | No |
| `xray_tracing` | Traces with X-Ray | `bool` | `false` | No |
| `detailed_metrics` | Metrics for each route | `bool` | `false` | No |
| `role` | `{ arn }` of your own role for the AWS services | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Limit for the role of the module | `string` | `null` | No |
| `encryption` | `customer_key` or `aws_key`, for the log groups | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your key. Needed only when a log group is made with `customer_key` | `string` | `null` | No |
| `access_logs` | `{ create = false, retention_in_days = 3, format = null, firehose = { arn } }` | `object({...})` | `{}` | No |
| `execution_logs` | `{ create = false, retention_in_days = 3, level = "ERROR", full_messages = false }` | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the API | No |
| `arn` | ARN of the API, for policies of people who change it | No |
| `execution_arn` | For your own policy for single routes: `execute-api:Invoke` on `<execution_arn>/<stage>/<METHOD>/<path>` | No |
| `invoke_policy_json` | IAM policy that may call every route with `iam`, for `inline_policies` of `security/iam/role`. With `openapi` the whole stage. Null without such a route | No |
| `stage_arn` | ARN of the stage, for a web ACL that is attached somewhere else | No |
| `url` | Address without `/` at the end, for the environment variables of callers | No |
| `version` | Fingerprint of the API, for `canary.stable_version` | No |
| `domain_target` | Name for the alias record in Route 53. Null without a public domain made here | No |
| `domain_zone_id` | Hosted zone ID for the same record | No |
| `domain_arn` | ARN of the domain, for `security/ram` | No |
| `domain_id` | ID of the private domain, for `domain.id` of another call | No |
| `role_arn` | Role that calls the AWS services, for the policy of a queue, bus or key | No |
| `vpc_link_ids` | Label to VPC link ID, for `vpc_links[*].existing` of another call | No |
| `backend_certificate` | Public certificate that your backends must trust | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `routes`, `authorizers` and all else in the document | In place, and a new deployment. Callers see the old version until then |
| `stage_name` | **The stage is made again.** The API is down for a moment, and the default address changes |
| `domain.name` | The domain is made again. Point the DNS record to the new target |
| `application`, `environment`, `name` | The API is renamed. Log groups, the role and usage plans are made again or renamed |
| `endpoint.type` | In place, with limits of AWS: first set `strict = false`, and `PRIVATE` cannot become `EDGE`. Make a new API when you can |
| `endpoint.security_policy` | In place, takes about 15 minutes |
| `cache.size` | In place. The cache is made new and empty, which takes about 4 minutes |
| Subnets or groups of a VPC link | A new link is made first, then the API changes to it |
| `backend_certificate.create` | A certificate ends after a year. Make a new one with `terraform apply -replace` on `aws_api_gateway_client_certificate.this[0]`, and let the backends trust both |
| `access`, `endpoint.vpc_endpoints` | In place, and published in the same apply |

### Move from 3.1.0

The released module `integration/api-gateway` made REST APIs. This module replaces it, at a new path. The API keeps its ID when its name
stays the same, because the addresses of the API, stage, deployment and domain in the state are the same.

| 3.1.0 | Now |
| --- | --- |
| `routes = { "/orders" = { methods = { GET = { lambda_function_arn } } } }` | `functions`, and `routes = { "GET /orders" = { authorizer = "none", function = "orders" } }` |
| `lambda_authorizers`, `authorizers` | `authorizers` with `lambda` or `cognito` |
| `request_validators` | Not needed: `body_model` and `parameters` are checked |
| `integration` of a method | `http`, `sqs`, `step_functions`, `event_bus`, `aws_service`, `mock`, or `openapi` |
| Stage named after the environment | Set `stage_name = "<environment>"`, **or the address changes** |
| Access logs and X-Ray always on | Off by default. The old log group is deleted: export it first if you need it |
| `custom_domain` | `domain` |
| Open to the internet | Private by default. **Set `endpoint = { type = "REGIONAL" }` to keep it on the internet** |
| TLS 1.0 allowed at the default address | TLS 1.2 or newer. AWS advises `strict = false` in `endpoint` first, and `strict` after you looked at the traffic |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `CloudWatch Logs role ARN must be set in account settings` | The account has no role for logs | Call `account-settings/api-gateway` |
| `Private REST API doesn't have a resource policy attached to it` | A private API without a policy | Do not delete the policy by hand |
| 403 `Missing Authentication Token` | The path or method does not exist | Compare the address with `routes`, and look for the stage name |
| 403 `Forbidden` at the default address | It is off, because there is a domain | Use the domain, or `domain.keep_default_endpoint` |
| 403 with an API key | The key is not in a plan, or is turned off | `usage_plans[*].api_key_ids` |
| 500 `Internal server error` without a log of your function | API Gateway may not call it, or it returns a wrong format | `functions`, then `execution_logs` |
| 500 at a route for an AWS service | The role or the resource policy of the service refuses | `role_arn` in the policy of the queue or key, then `execution_logs` |
| 504 | The backend needs more than `timeout_seconds` | Use `sqs`, `step_functions` or `stream` |
| `Too Many Requests` at apply | AWS allows one deployment each 5 seconds and one domain each 30 seconds | Apply again |
| 401 with a good token | `issuer` or `audiences` are not the same as in the token | Compare with `iss` and `aud` |
| The private backend fails after a long pause | AWS puts a VPC link to sleep after 60 days without traffic | Call again after some minutes |

### Quotas

| Quota | Default | Can be raised |
| --- | --- | --- |
| Requests each second for the account and Region, all APIs together | 10,000, in some Regions 2,500 | Yes |
| Size of a request or an answer without `stream` | 10 MB | No |
| Time for an answer without `stream` | 29 seconds | Yes, not with `EDGE` |
| Paths for each API | 300 | Yes |
| Authorizers for each API | 10 | Yes |
| Size of the policy (`access`) | 8,192 characters | Yes |
| Size of the document | 6 MB | No |
| Routing rules for each domain | 50 | Yes |
| VPC links for each Region | 20 | Yes |
| API keys for each Region | 10,000 | No |

All quotas: [for the account](https://docs.aws.amazon.com/apigateway/latest/developerguide/limits.html) and
[for REST APIs](https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-execution-service-limits-table.html).

### Sandbox test

`tests/sandbox` publishes an API, adds each kind of route, authorizer and log, then a canary. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **It sets the logging role of API Gateway for the whole account and Region, and removes it at the end.** Do not run it where other APIs
  write logs.
- The helper `tests/sandbox/backends` makes a function, a user pool, a queue, an event bus and an API key.
- The KMS key is deleted after 7 days. A log group `API-Gateway-Execution-Logs_*` can stay: delete it by hand.
- It does not send requests, and does not test domains, private APIs, VPC links, WAF, the cache, or other accounts and Regions.

## AWS References

- REST or HTTP: <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-vs-rest.html>
- JWT authorizers: <https://docs.aws.amazon.com/apigateway/latest/developerguide/rest-api-jwt-authorizer.html>
- TLS policies: <https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-security-policies-list.html>
- VPC links V2: <https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-vpc-links-v2.html>
- Policies and sign-in together: <https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-authorization-flow.html>
- Routing rules: <https://docs.aws.amazon.com/apigateway/latest/developerguide/rest-api-routing-mode.html>
- Private domains: <https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-private-custom-domains.html>
- Execution logs: <https://docs.aws.amazon.com/apigateway/latest/developerguide/rest-api-execution-logging.html>
- Streaming: <https://docs.aws.amazon.com/apigateway/latest/developerguide/response-transfer-mode.html>
- Roles without `aws:SourceArn`: <https://docs.aws.amazon.com/apigateway/latest/developerguide/cross-service-confused-deputy-prevention.html>
- Recommended alarms: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Best_Practice_Recommended_Alarms_AWS_Services.html>
- AgentCore Gateway (MCP): <https://docs.aws.amazon.com/apigateway/latest/developerguide/mcp-server.html>
