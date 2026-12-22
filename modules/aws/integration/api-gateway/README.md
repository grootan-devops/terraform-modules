# AWS API Gateway (HTTP and WebSocket) Module

Creates one Amazon API Gateway HTTP API or WebSocket API (`aws_apigatewayv2_*`) with its
authorizers, integrations, routes, stages, custom domains, VPC links and access logging, and
optional per-stage CloudWatch alarms. It is the front door for Lambda functions, private
load balancers and Cloud Map services, and for a fixed set of AWS-service actions (SQS,
EventBridge, Kinesis, Step Functions, AppConfig). REST APIs (`aws_api_gateway_*`) are out of scope.

### Architecture & Managed Resources

![integration/api-gateway architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

One module call creates one API. `api.protocol_type` selects `HTTP` (default) or `WEBSOCKET`;
changing it replaces the API and everything on it.

| Resource | Owned or referenced | Created when |
| --- | --- | --- |
| `aws_apigatewayv2_api` | Owned | Always |
| `aws_apigatewayv2_authorizer` | Owned | Per `authorizers` entry (JWT or Lambda `REQUEST`) |
| `aws_apigatewayv2_integration` | Owned | Per `integrations` entry |
| `aws_apigatewayv2_route` | Owned | Per `routes` entry |
| `aws_apigatewayv2_stage` | Owned | Per `stages` entry; on HTTP an empty `stages` gives one `$default` stage |
| `aws_apigatewayv2_deployment` | Owned | One, only when a stage deploys manually (every WebSocket stage, or HTTP with `auto_deploy = false`) |
| `aws_apigatewayv2_domain_name` | Owned | Per `custom_domains` entry with `create = true` |
| `aws_apigatewayv2_api_mapping` | Owned | Per `custom_domains[*].mappings` entry |
| `aws_apigatewayv2_vpc_link` | Owned | Per `vpc_links` entry with `network` |
| `aws_security_group`, `aws_vpc_security_group_egress_rule` | Owned | One group per created VPC link, one rule per `egress_rules` entry |
| `aws_lambda_permission` | Owned | Per Lambda integration and per Lambda authorizer |
| `aws_apigatewayv2_model`, `_route_response`, `_integration_response` | Owned | WebSocket only, per entry |
| Access-log group (child `observability/cloudwatch/log-group`) | Owned | `logging.enabled = true` (default) |
| Alarms (child `observability/cloudwatch/alarm`) | Owned | `alarms.create = true` |
| KMS key | Referenced (`kms_key_arn`) | Caller creates it with `security/kms` |
| Lambda functions, load balancers and listeners, Cloud Map services | Referenced (`integrations[*].lambda`, `load_balancer`, `cloud_map`) | Caller |
| ACM certificates | Referenced (`custom_domains[*].certificate_arn`) | Caller, `security/acm` |
| IAM roles for AWS-service integrations and authorizer credentials | Referenced (`credentials_arn`) | Caller |
| Existing VPC links and custom domains | Referenced (`existing_id`, `create = false`) | Caller |
| Route 53 alias records, mTLS truststore objects, SNS topic | Referenced or left to the caller | Caller |

Not created: REST APIs, usage plans, API keys, WAF associations, `aws_api_gateway_account`, KMS keys
or key policies, ACM certificates, Route 53 records, S3 truststore buckets, Lambda functions, load
balancers, Cloud Map services, IAM roles, and WebSocket `@connections` callback permissions (use the
`execution_arn` output for those). The module does not use `body` (OpenAPI import), quick create or
routing rules.

**Integration kinds.** Each integration sets exactly one typed target object. The module decides the
kind from which object is set, never from the ARN or URL inside it, so a target created in the same
apply (an invoke ARN that is unknown at plan) plans without `for_each` errors:

| Target object | Value | Integration type | Notes |
| --- | --- | --- | --- |
| `lambda = { invoke_arn }` | `arn:<p>:apigateway:<region>:lambda:path/2015-03-31/functions/<function ARN>/invocations` | `AWS_PROXY` (WebSocket: `websocket.type` `AWS` or `AWS_PROXY`) | Module writes `aws_lambda_permission`; payload format 1.0 or 2.0 (default 2.0) |
| `http = { url }` | `https://...` | `HTTP_PROXY` (WebSocket: `HTTP` or `HTTP_PROXY`) | Plaintext `http://` is rejected; payload format 1.0 only |
| `load_balancer = { listener_arn }` | `arn:<p>:elasticloadbalancing:...:listener/...` | `HTTP_PROXY` over `VPC_LINK` | HTTP only; needs `vpc_link` and `tls_server_name` or `plaintext_private_ok = true`; payload format 1.0 only |
| `cloud_map = { service_arn }` | `arn:<p>:servicediscovery:...:service/...` | `HTTP_PROXY` over `VPC_LINK` | Same as above |
| `aws_service = { subtype, credentials_arn }` | One of ten subtypes and a role ARN | `AWS_PROXY` with `integration_subtype` | HTTP only; `request_parameters` carry the action's parameters; payload format 1.0 only |
| none, `websocket.type = "MOCK"` | | `MOCK` | WebSocket only |

**Inputs unknown at plan.** Every `for_each` is keyed by map keys or by which objects are set:
Lambda permissions by the integration and authorizer keys, the VPC link subnet check by the
`vpc_links` key. ARNs, IDs and URLs may be unknown at plan (created in the same apply). Checks that
read them (target shapes, same-account and same-Region preconditions, the subnet check, the KMS key
check) then run at apply. `tests/compositions/unknown-inputs` plans and applies such a stack.

**Stages.** On HTTP, an empty `stages` (the default) gives one stage named `$default` under the
key `default`, auto-deployed. WebSocket needs at least one explicit stage (for example
`{ live = {} }`); the implicit `$default` stage is not applied to WebSocket APIs.

**Deployments.** HTTP stages default to `auto_deploy = true`. WebSocket stages cannot auto deploy, so
the module keeps one `aws_apigatewayv2_deployment` with a trigger hash over `api`, `authorizers`,
`integrations`, `routes`, `websocket_models` and `vpc_links` (plus `deployment.triggers`). Any change
there creates a new deployment (`create_before_destroy`) and moves every manual stage to it.
Auto-deploy stages never carry a `deployment_id`, so they do not drift.

**Access logs.** One log group, `/aws/apigateway/<application>-<environment>-<name>`, serves every
stage (the stage name is not used in the log group name because `$default` contains `$`). The
default format is JSON on one line. HTTP: the AWS JSON example from the HTTP API logging page
(`requestId`, `ip`, `requestTime`, `httpMethod`, `routeKey`, `status`, `protocol`, `responseLength`,
`extendedRequestId`) plus `stage`. WebSocket: `requestId`, `extendedRequestId`, `ip`, `requestTime`,
`routeKey`, `eventType`, `connectionId`, `status` and `stage`, all from the WebSocket logging page.

**Backup and recovery.** Exempt (standard 03 section 3.2): API Gateway is not on the AWS Backup
feature-availability page, and the API configuration is code. Recovery is `terraform apply` of the
same inputs. To keep a point-in-time copy of an API definition, export it with the
`aws_apigatewayv2_export` data source or `aws apigatewayv2 export-api` (the module does not use it).
Access logs are kept for `logging.retention_in_days` (default 90).

**High availability.** There is no `ha` object. API Gateway is a regional service with no
Availability Zone setting; the HA controls are stage throttling, alarms and, for a multi-Region
design, a second stack in another Region behind DNS failover. The AWS wording on API Gateway regional
redundancy was not read (spec O18): regional by design, not verified. VPC link subnets should span
Availability Zones; AWS lists the supported Availability Zones per Region (spec O17, not checked at
plan time).

**No role.** The module creates no IAM role, so there is no `permissions_boundary_arn` input and no
`role_arn` output. AWS-service integrations and Lambda authorizer credentials take caller-owned role
ARNs.

### Security & Compliance Guardrails

- **Route authorization is mandatory.** `routes[*].authorization.type` has no default. `NONE` is the
  visible opt-in to unauthenticated access. JWT routes must name a `jwt` authorizer and CUSTOM routes
  a `lambda` authorizer; `NONE` and `AWS_IAM` name none. Scopes only with JWT.
- **Public exposure.** HTTP and WebSocket APIs are internet-facing; there is no private endpoint type
  and AWS WAF cannot be associated with HTTP or WebSocket stages. Put CloudFront with AWS WAF in front
  (the plan's `edge-api` composition) and set `api.disable_execute_api_endpoint = true` so clients
  cannot bypass it. Stage throttling is on by default (rate 100, burst 200).
- **Encryption in transit.** Custom domains use the `TLS_1_2` security policy, the only value for
  HTTP and WebSocket APIs. Public integration URLs must be `https://`. Private integrations verify
  the backend certificate with `tls_server_name`; plaintext needs `plaintext_private_ok = true`.
- **Mutual TLS.** `custom_domains[*].mutual_tls` needs `api.disable_execute_api_endpoint = true`, so
  the default endpoint cannot skip client certificate checks.
- **VPC links.** Each created link gets its own security group with no ingress and no default egress;
  only `egress_rules` (TCP, one port, one target security group each) are allowed. Allow ingress
  from `vpc_link_security_group_ids` on the load balancer.
- **Lambda permissions.** Integrations grant `lambda:InvokeFunction` to `apigateway.amazonaws.com`
  with `source_arn = <execution_arn>/*` (any stage, route and method of this API). Authorizers grant
  `source_arn = <execution_arn>/authorizers/<id>`. The function must be in the caller's account.
- **Same account.** Lambda functions, listeners, Cloud Map services, credentials roles
  (`aws_service.credentials_arn`, `websocket.credentials_arn`, `lambda.credentials_arn`) and custom
  domain certificates must be in the caller's account. Preconditions compare the account field of
  each ARN with `aws_caller_identity`; when an ARN is unknown at plan the check runs at apply.
- **Secrets.** The module has no secret input. Stage variables, request parameters and templates are
  stored in plaintext in state and in the API definition; never put secrets there.
- **Encryption at rest.** The access-log group is encrypted with `kms_key_arn`. No `apigatewayv2`
  resource has a KMS argument.

**KMS key check.** `data.tf` reads the key and fails the plan unless it is enabled, customer
managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, in the caller's account, and in the partition and
Region of the API (CloudWatch Logs needs the key in the log group's Region). When the key is created
in the same apply, these checks run at apply time. The log-group child repeats the check.

**Caller key policy statements.** The module creates no key policy. Add these when you create the key
with `security/kms` (source: CloudWatch Logs encryption page):

| # | Principal | Actions | Condition | `security/kms` field |
| --- | --- | --- | --- | --- |
| K1 | `logs.<region>.amazonaws.com` (same Region as the key) | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` (AWS text: `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:Describe*`) | `StringEquals kms:EncryptionContext:aws:logs:arn = arn:<partition>:logs:<region>:<account>:log-group:/aws/apigateway/<application>-<environment>-<name>` | `service_principals` with `encryption_context` |
| K2 | The role that runs Terraform | `kms:DescribeKey`, called directly by the module's key check (`data.aws_kms_key`), not through CloudWatch Logs | None. A `kms:ViaService` condition would block the direct call. | The role's IAM policy, or `key_user_arns` (its statement has no condition) |
| K3 | Roles that read the logs (`GetLogEvents`, `FilterLogEvents`, `StartQuery`) | Key-user actions | None in the key policy: the `security/kms` `key_user_arns` statement carries no condition. To limit use to CloudWatch Logs, add `StringEquals kms:ViaService = logs.<region>.amazonaws.com` in the role's IAM policy. | `key_user_arns` |

The module has no roles of its own that need key access. Whether the log delivery principal needs
extra key statements is open (spec O6, sandbox).

**Deployer permissions.** The role that applies this module needs `logs:CreateLogDelivery`,
`UpdateLogDelivery`, `DeleteLogDelivery`, `GetLogDelivery`, `ListLogDeliveries`, `PutResourcePolicy`,
`DescribeResourcePolicies`, `CreateLogGroup`, `DescribeLogGroups`, `DescribeLogStreams`,
`GetLogEvents` and `FilterLogEvents` (HTTP API logging page), `iam:PassRole` on the caller roles in
`credentials_arn`, `kms:DescribeKey`, `ec2:DescribeSubnets` when `vpc_links` creates a link (the
subnet check reads `aws_subnets`), and the API Gateway, EC2 security group and Lambda permission
actions listed in the [Service Authorization Reference](https://docs.aws.amazon.com/service-authorization/latest/reference/reference_policies_actions-resources-contextkeys.html).

**IAM eventual consistency.** A caller role created in the same apply as the integration or
authorizer that uses it can fail with an invalid-parameter error. Re-run `terraform apply`
(standard 05).

Security best practices: <https://docs.aws.amazon.com/apigateway/latest/developerguide/security-best-practices.html>.
Security Hub API Gateway controls: <https://docs.aws.amazon.com/securityhub/latest/userguide/apigateway-controls.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.17.0` |
| `hashicorp/aws` | `>= 6.75.0` |

Designed and validated against `hashicorp/aws` 6.75.0. Unit and composition tests were run on
Terraform 1.17.3. The module
has no `provider` block and no `region` input; the calling stack's provider sets the Region.

Child modules: `observability/cloudwatch/log-group` (access logs) and
`observability/cloudwatch/alarm` (alarms), both in this repository.

## Usage Examples

Replace `<version>` with the release tag your stack pins.

### Minimal Working Example

```hcl
module "api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = module.kms.arn
}
```

This creates an HTTP API with the implicit `$default` stage (throttled, access-logged) and no routes,
so every request gets 404 until you add `integrations` and `routes` as below.

### Complete Production Example

```hcl
module "api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn

  api = {
    disable_execute_api_endpoint = true
    cors = {
      allow_origins = ["https://shop.example.com"]
      allow_methods = ["GET", "POST"]
    }
  }

  authorizers = {
    cognito = {
      jwt = {
        issuer   = "https://cognito-idp.us-east-1.amazonaws.com/${module.cognito.user_pool_id}"
        audience = [module.cognito.client_ids["web"]]
      }
    }
  }

  vpc_links = {
    private = {
      network      = { vpc_id = module.vpc.vpc_id, subnet_ids = module.vpc.private_subnet_ids }
      egress_rules = { inventory_alb = { security_group_id = module.inventory_alb.security_group_id, port = 443 } }
    }
  }

  integrations = {
    orders    = { lambda = { invoke_arn = module.orders_lambda.invoke_arn } }
    inventory = { load_balancer = { listener_arn = module.inventory_alb.https_listener_arn }, vpc_link = "private", tls_server_name = "inventory.internal.example.com" }
    submit = {
      aws_service        = { subtype = "SQS-SendMessage", credentials_arn = module.apigw_sqs_role.arn }
      request_parameters = { QueueUrl = module.orders_queue.url, MessageBody = "$request.body" }
    }
  }

  routes = {
    list   = { route_key = "GET /orders", integration = "orders", authorization = { type = "JWT", authorizer = "cognito", scopes = ["orders/read"] } }
    submit = { route_key = "POST /orders", integration = "submit", authorization = { type = "JWT", authorizer = "cognito", scopes = ["orders/write"] } }
    stock  = { route_key = "GET /inventory/{sku}", integration = "inventory", authorization = { type = "AWS_IAM" } }
  }

  stages = {
    default = { name = "$default", throttling = { rate_limit = 200, burst_limit = 400 } }
  }

  custom_domains = {
    public = {
      domain_name     = "api.example.com"
      certificate_arn = module.acm.arn
      mappings        = { root = { stage = "default" } }
    }
  }

  logging = { retention_in_days = 365 }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
  }
}
```

`examples/minimal` and `examples/complete` hold runnable versions of both.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application label; first part of the rendered name and the `Application` tag. Tag value characters only. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of `<application>-<environment>-<name>`, which must be at most 128 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN of the symmetric customer managed key that encrypts the access-log group. ARN form only. | `string` | **Required** | Yes |
| `tags` | Caller tags, at most 46, merged under the mandatory tags. | `map(string)` | `{}` | No |
| `api` | `protocol_type` (`HTTP`, `WEBSOCKET`), `description`, `version`, `ip_address_type` (`ipv4`, `dualstack`), `disable_execute_api_endpoint`, `route_selection_expression` (required for WebSocket), `cors` (HTTP). | `object({...})` | `{}` | No |
| `authorizers` | Map of `{ jwt = { issuer, audience, identity_source } }` or `{ lambda = { invoke_arn, payload_format_version, simple_responses, result_ttl_in_seconds, identity_sources, credentials_arn } }`. | `map(object({...}))` | `{}` | No |
| `integrations` | Map of `{ lambda = { invoke_arn }, http = { url }, load_balancer = { listener_arn }, cloud_map = { service_arn }, aws_service = { subtype, credentials_arn }, method, payload_format_version, timeout_milliseconds, vpc_link, tls_server_name, plaintext_private_ok, description, request_parameters, response_parameters, websocket }`; exactly one target object per entry (none only for a WebSocket `MOCK`). | `map(object({...}))` | `{}` | No |
| `routes` | Map of `{ route_key, integration, authorization = { type, authorizer, scopes }, operation_name, websocket }`. `authorization.type` has no default. | `map(object({...}))` | `{}` | No |
| `stages` | Map of `{ name, description, auto_deploy, variables, throttling = { rate_limit, burst_limit }, detailed_metrics_enabled, route_settings, websocket }`. Empty on HTTP gives one `$default` stage (key `default`); WebSocket needs at least one entry. | `map(object({...}))` | `{}` | No |
| `logging` | `{ enabled, retention_in_days, format }` for the access-log group. | `object({...})` | `{}` (`enabled = true`, `retention_in_days = 90`, `format = null`) | No |
| `custom_domains` | Map of `{ domain_name, create, certificate_arn, ownership_verification_certificate_arn, ip_address_type, mutual_tls = { truststore_uri, truststore_version }, mappings = map({ stage, base_path }) }`. | `map(object({...}))` | `{}` | No |
| `vpc_links` | Map of `{ existing_id }` or `{ network = { vpc_id, subnet_ids }, egress_rules = map({ security_group_id, port, protocol }) }`. HTTP only. | `map(object({...}))` | `{}` | No |
| `websocket_models` | Map of `{ content_type, schema, description }`, keyed by the alphanumeric model name. WebSocket only. | `map(object({...}))` | `{}` | No |
| `deployment` | `{ description, triggers }` for the manual deployment. | `object({...})` | `{}` | No |
| `alarms` | `{ create, sns_topic_arn, disabled, thresholds }` (standard 03 section 3.1). | `object({...})` | `{}` (`create = false`) | No |

Field defaults inside the objects:

| Field | Default | Source |
| --- | --- | --- |
| `api.protocol_type` | `HTTP` | Spec section 3.1 |
| `api.ip_address_type` | `ipv4` | Provider default |
| `api.disable_execute_api_endpoint` | `false` (not derived from `environment`) | Spec section 3.1 |
| `authorizers[*].jwt.identity_source` | `$request.header.Authorization` | Module default |
| `authorizers[*].lambda.payload_format_version` | `2.0` on HTTP (required by the provider for HTTP Lambda authorizers) | Spec O10, module default |
| `authorizers[*].lambda.result_ttl_in_seconds` | `0` without identity sources, `300` with them (caching needs an identity source) | HTTP Lambda authorizer page |
| `integrations[*].payload_format_version` | `2.0` for `lambda`, `1.0` for the others (the only value AWS accepts for them); not set on WebSocket | Spec O10, AWS `PayloadFormatVersion` |
| `integrations[*].method` | `POST` for Lambda; `ANY` for HTTP URL and private targets; `POST` for WebSocket URL targets | Module default |
| `integrations[*].timeout_milliseconds` | null (AWS: 30000 HTTP, 29000 WebSocket) | Provider |
| `stages` | `{}`: on HTTP one stage `$default` under key `default`; WebSocket requires explicit stages | Module default |
| `stages[*].name` | The map key | Spec section 3.1 |
| `stages[*].auto_deploy` | `true` on HTTP, `false` on WebSocket | Spec section 3.1 |
| `stages[*].throttling` | `rate_limit = 100`, `burst_limit = 200` | Spec O10, module default |
| `stages[*].detailed_metrics_enabled` | `false` (detailed metrics cost extra) | Module default |
| `logging.enabled` | `true` | Standard 02, 08 section 8.3 |
| `logging.retention_in_days` | `90` | Spec O10, module default |
| `custom_domains[*].create` | `true` | Spec section 3.1 |
| `custom_domains[*].ip_address_type` | `ipv4` | Provider default |
| `vpc_links[*].egress_rules[*].protocol` | `tcp` (the only allowed value) | Spec section 3.1 |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | API ID. | No |
| `arn` | API ARN. | No |
| `name` | Rendered API name. | No |
| `endpoint` | Default endpoint (`https://` or `wss://`); still output when the default endpoint is disabled. | No |
| `execution_arn` | `arn:<partition>:execute-api:<region>:<account>:<api-id>`, for Lambda permissions and `@connections` policies. | No |
| `stage_arns` | Map of stage key to stage ARN. | No |
| `stage_invoke_urls` | Map of stage key to invoke URL. | No |
| `stage_execution_arns` | Map of stage key to stage execution ARN. | No |
| `authorizer_ids` | Map of authorizer key to ID; `{}` without authorizers. | No |
| `authorizer_source_arns` | Map of Lambda authorizer key to `<execution_arn>/authorizers/<id>`; `{}` without Lambda authorizers. | No |
| `custom_domains` | Map of domain key to `{ arn, target_domain_name, hosted_zone_id }` for the Route 53 alias; values null for `create = false`. | No |
| `vpc_link_ids` | Map of VPC link key to ID (created or referenced). | No |
| `vpc_link_arns` | Map of VPC link key to ARN; null for `existing_id` entries. | No |
| `vpc_link_security_group_ids` | Map of created VPC link key to its security group ID. | No |
| `access_log_group_name` | Access-log group name; null when `logging.enabled = false`. | No |
| `access_log_group_arn` | Access-log group ARN; null when `logging.enabled = false`. | No |
| `kms_key_arn` | The caller's key, read back from the key check. Never null. | No |
| `alarm_arns` | Map of alarm key to ARN; `{}` when alarms are off. | No |

There is no `role_arn` (no role) and no `backup_plan_arn` (backup exempt).

## Decisions and defaults

Owner decisions:

| Item | Decision |
| --- | --- |
| Scope (spec F1, O1) | HTTP and WebSocket APIs only (`aws_apigatewayv2_*`). REST would be a separate `integration/api-gateway-rest` module. |
| Path (spec F2, O3) | `modules/aws/integration/api-gateway`. |
| One module or two (spec F4, O2) | One module; `api.protocol_type` selects the protocol and cross-variable validation rejects settings of the other protocol. |
| Roles (spec F6, O4) | Caller-owned roles for AWS-service integrations (`aws_service.credentials_arn`), WebSocket integrations (`websocket.credentials_arn`) and Lambda authorizers (`lambda.credentials_arn`). The module creates no role. |

Spec recommended defaults applied for the other open questions:

| Spec item | Default applied |
| --- | --- |
| O5 `aws_api_gateway_account` | Not managed. **Prerequisite for WebSocket logging:** WebSocket access logs (on by default through `logging.enabled`) and execution logs (`stages[*].websocket.logging_level`) need the account-level CloudWatch Logs role (`cloudWatchRoleArn`, set with `aws_api_gateway_account.cloudwatch_role_arn`) once per account and Region, before the stage is created. Without it the stage fails to create. HTTP APIs do not use it. Set it in the account baseline, or set `logging.enabled = false` on WebSocket. |
| O6 Access-log delivery | No `producers` passed to the log-group child (no log resource policy). Sandbox decides. |
| O7 Lambda permission owner | This module writes `aws_lambda_permission` with `source_arn = <execution_arn>/*`. A Lambda module's own invoker grants can coexist. |
| O8 mTLS truststore | Input only. A truststore in an SSE-KMS bucket and `ownership_verification_certificate_arn` (needed for ACM-imported or Private CA certificates) are not checked at plan time. |
| O9 Certificate | Region must equal the API's Region (precondition). RSA keys assumed; key algorithm not checked. |
| O10 Module defaults | Throttling 100/200, retention 90 days, payload format 2.0, alarm thresholds as listed below. No heuristic check for secret-looking stage variable names. |
| O11 Stage and variable name patterns | Validated: stage name `$default` or 1 to 128 of `A-Za-z0-9_-`; variable name 1 to 64 of `A-Za-z0-9_`; value 1 to 512 of `A-Za-z0-9-._~:/?#&=,`. |
| O12 WebSocket `route_selection_expression` | Required for WebSocket, rejected for HTTP. |
| O13 Required access-log variables | Default JSON format per protocol (see Access logs). |
| O14 CORS credentials with `*` origin | Not validated. |
| O15 Schema diff | Argument names were checked against the `hashicorp/aws` 6.75.0 schema during implementation; the validation agent repeats it. |
| O16 Combination table in standard 09 | Not added; the table below is the module's copy. Owner decision. |
| O17 VPC link Availability Zones | README only. |
| O18 HA wording | Regional by design, not verified. |
| O19 Domain security policy | Fixed `TLS_1_2`. |
| O20 Cognito outputs | The caller builds the issuer URL `https://cognito-idp.<region>.amazonaws.com/<user pool ID>` and passes app client IDs as `audience`. |
| O21 Plan rows | Owner. Outputs are `stage_arns` (map), there is no `web_acl_arn` input. |

## Alarms

Off by default. With `alarms.create = true`, the module creates one alarm per base key and stage, keyed
`<base>__<stage key>`, in namespace `AWS/ApiGateway` with dimensions `ApiId` and `Stage` (the stage
name, so `$default` for the default stage). All alarms use a 300-second period, 1 evaluation period
and `treat_missing_data = notBreaching`. Thresholds are module defaults, not AWS guidance; override one
with `alarms.thresholds["<key>"]` and skip one with `alarms.disabled`. Unknown keys fail validation.
`alarms.create = true` without `sns_topic_arn` produces a warning.

| Base key | Protocol | Metric | Statistic | Threshold | What to do |
| --- | --- | --- | --- | --- | --- |
| `http_5xx` | HTTP | `5xx` | Sum | >= 5 | Check the access log for the failing route, then the integration (Lambda errors, backend health, VPC link state, timeout). |
| `http_4xx` | HTTP | `4xx` | Sum | >= 100 | Check 401/403 (authorizer), 404 (route) and 429 (throttling) in the access log. |
| `latency_p99` | HTTP | `Latency` | p99 | > 5000 ms | Compare with `integration_latency_p99`; if only this is high, check authorizer latency. |
| `integration_latency_p99` | HTTP | `IntegrationLatency` | p99 | > 4000 ms | Check the backend: Lambda duration, target health, dependencies. |
| `ws_integration_error` | WebSocket | `IntegrationError` | Sum | >= 5 | Check the integration's logs for the failing route key. |
| `ws_execution_error` | WebSocket | `ExecutionError` | Sum | >= 1 | Check integration permissions, credentials role and timeout. |
| `ws_client_error` | WebSocket | `ClientError` | Sum | >= 100 | Check authorizer denials, throttling and malformed messages. |

Not alarmed on purpose: `Count`, `DataProcessed`, `ConnectCount` and `MessageCount` (volume and cost
metrics), and route-level metrics (sent only with detailed metrics, which cost extra).

## Plan-time validation

Each rule fails at plan with the given and allowed values, and each has an `expect_failures` unit
test. Rules that need the account or Region run as preconditions on the resource.

| # | Rule |
| --- | --- |
| V1 | `protocol_type` is `HTTP` or `WEBSOCKET`; `ip_address_type` is `ipv4` or `dualstack`. |
| V2 | HTTP-only settings are rejected on WebSocket: `cors`, JWT authorizers, authorizer `payload_format_version`, `simple_responses`, `result_ttl_in_seconds`, integration `payload_format_version`, `response_parameters`, `tls_server_name`, `vpc_link`, `aws_service`, `load_balancer`, `cloud_map`, `vpc_links`. |
| V3 | WebSocket-only settings are rejected on HTTP: `websocket` objects on integrations, routes and stages (including the `AWS`, `HTTP` and `MOCK` types), `route_settings` `logging_level` and `data_trace_enabled`, `websocket_models`, `route_selection_expression`. WebSocket requires `route_selection_expression`. |
| V4 | Exactly one of `lambda`, `http`, `load_balancer`, `cloud_map` or `aws_service` (none only for a WebSocket `MOCK`). `lambda.invoke_arn` is a Lambda invoke ARN, `http.url` an `https://` URL, `load_balancer.listener_arn` an ELB listener ARN, `cloud_map.service_arn` a Cloud Map service ARN; anything else fails and names the key. |
| V5 | `load_balancer` and `cloud_map` need `vpc_link` (a `vpc_links` key) and `tls_server_name` unless `plaintext_private_ok = true`; other targets forbid both. Functions, listeners, Cloud Map services and credentials roles must be in the caller's account (precondition). |
| V6 | `timeout_milliseconds` is 50 to 30000 (HTTP) or 50 to 29000 (WebSocket). |
| V7 | `aws_service.subtype` is one of the ten supported subtypes; `credentials_arn` is an IAM role ARN; `request_parameters` is non-empty. `payload_format_version` is `1.0`, or `2.0` only on `lambda` integrations (AWS: "For all other integrations, 1.0 is the only supported value"). `method` is an HTTP method, `POST` for `lambda`. WebSocket `websocket.type` matches the target (`AWS`/`AWS_PROXY` for `lambda`, `HTTP`/`HTTP_PROXY` for `http`, `MOCK` without a target). Response parameter keys are status codes 200 to 599. |
| V8 | JWT: `https://` issuer, 1 to 50 audiences. Lambda: invoke ARN shape, payload 1.0 or 2.0, simple responses only with 2.0, TTL 0 to 3600 and above 0 only with an identity source, role ARN credentials, function and credentials role in the caller's account (preconditions). Exactly one of `jwt` or `lambda`. |
| V9 | `authorization.type` is `NONE`, `AWS_IAM`, `JWT` or `CUSTOM` (HTTP) or `NONE`, `AWS_IAM`, `CUSTOM` (WebSocket); JWT and CUSTOM reference a matching authorizer; `NONE` and `AWS_IAM` none; up to 10 scopes, only with JWT. |
| V10 | WebSocket CUSTOM authorization only on `$connect`. |
| V11 | HTTP `route_key` is `$default` or `<METHOD> /<path>`; WebSocket route keys are non-empty; route keys are unique; each route names an existing integration; model references name existing models. |
| V12 | `logging.format` is a single line of at most 3072 characters. |
| V13 | Stage name `$default` or 1 to 128 of `A-Za-z0-9_-`, unique; stage and deployment descriptions at most 1024; at most 100 stage variables, names 1 to 64 of `A-Za-z0-9_`, values 1 to 512 of `A-Za-z0-9-._~:/?#&=,`. |
| V14 | `logging_level` is `ERROR`, `INFO` or `OFF`; throttling limits are non-negative. |
| V15 | `auto_deploy = true` is rejected on WebSocket; a manual stage needs at least one route; WebSocket needs at least one explicit stage. Each `route_settings` entry names an existing route key. |
| V16 | `domain_name` follows RFC 1035 (labels up to 63, total up to 255); a wildcard only as the first label; unique across entries. |
| V17 | `create = true` needs an ACM `certificate_arn` in the API's Region and the caller's account (preconditions); `create = false` forbids `certificate_arn`, `ownership_verification_certificate_arn` and `mutual_tls`. `ip_address_type` is `ipv4` or `dualstack`. |
| V18 | `truststore_uri` is `s3://<bucket>/<key>`; mTLS needs `api.disable_execute_api_endpoint = true`. |
| V19 | Mapping `stage` is a `stages` key; `base_path` is 1 to 300 characters of letters, digits and `$-_.+!*'()/`; one mapping per base path per domain. |
| V20 | `existing_id` xor `network`; `network` needs a VPC ID, at least one subnet and at least one egress rule; every subnet must exist in `vpc_id` (precondition with one `data.aws_subnets` per link, filtered on `vpc-id` and `subnet-id`; read at apply when the subnet IDs are unknown at plan); egress rules are TCP to an `sg-` group on one port, keys `^[a-z][a-z0-9_]{0,31}$`; no VPC links on WebSocket. |
| V21 | At most 300 integrations on HTTP (not adjustable). |
| V22 | `cors.allow_origins` is non-empty; `max_age` is non-negative. |
| Other | `environment` value; `tags` at most 46 and no `aws:` keys; `kms_key_arn` ARN form; rendered name and child names (`-<key>`) at most 128; key patterns `^[a-z][a-z0-9_]{0,31}$` (models `^[a-z][a-z0-9]{0,31}$`); log group name characters when logging is on; `alarms` unknown keys and topic ARN; reserved trigger key `module_configuration`. |

Same-account rule limits: the check compares the account field of each ARN with the caller's
account. It cannot tell whether a cross-account resource would work through a resource policy; the
module does not support cross-account targets. When an ARN is unknown at plan (created in the same
apply) the precondition runs at apply.

Not checked at plan time: account quotas that can be raised (routes 300, stages 10, authorizers 10,
VPC links 10 per Region, subnets per VPC link 10, custom domains 120 per Region), the ACM certificate
type for mTLS ownership verification, and provider `CustomizeDiff` rules that do not run under mocks.

## Lifecycle, replacement and known caveats

- **Replacement (ForceNew).** `api.protocol_type` replaces the API, so every stage, authorizer,
  integration, route, mapping and permission is recreated and the default endpoint changes. Stage
  `name`, integration type and subtype (switching the target object, `aws_service.subtype`, `websocket.type`),
  custom domain `domain_name`, and VPC link subnets and security groups also replace their resource.
  Recreation is accepted (standard 05) and recorded in `CHANGELOG.md`.
- **Order.** Integrations and VPC links use `create_before_destroy`, so routes never point at a
  deleted integration. The manual deployment depends on every route, integration, authorizer, model
  and response.
- **Deployment rate.** `CreateDeployment` is limited to 1 request per 5 seconds per account and
  `CreateDomainName` to 1 per 30 seconds. Avoid parallel applies of several APIs in one account.
- **VPC links** become `INACTIVE` after 60 days without traffic (VPC links page). Plan for it on
  rarely used private routes.
- **Custom domains** are account-wide per Region; two stacks cannot create the same name (use
  `create = false` in the second). A WebSocket API cannot share a custom domain with an HTTP or REST
  API.
- **Account throttle.** The account-level limit (10,000 requests per second, burst 5,000 by default,
  lower in some Regions) is shared by every API in the Region; stage throttling keeps one API from
  starving the others.
- **WebSocket stages.** The implicit `$default` stage applies to HTTP only; WebSocket fails validation
  without explicit `stages` (for example `{ live = {} }`). Whether WebSocket accepts a stage named
  `$default` was not verified; the module allows it only when you set it explicitly.
- **WebSocket logging prerequisite.** WebSocket access and execution logs need the account-level
  CloudWatch Logs role (`cloudWatchRoleArn`) set in API Gateway account settings for the Region; the
  module does not manage `aws_api_gateway_account`. Set it before the first apply.
- **Execution logging.** WebSocket `logging_level` and `data_trace_enabled` write execution logs to an
  API Gateway-managed log group that this module does not own or encrypt.

## Quotas

| Quota | Value | Adjustable | Checked |
| --- | --- | --- | --- |
| Integrations per HTTP API | 300 | No | Yes |
| Routes per API | 300 | Yes | README |
| Stages per API | 10 | Yes | README |
| Authorizers per API | 10 | Yes | README |
| Audiences per JWT authorizer | 50 | No | Yes |
| Scopes per route | 10 | No | Yes |
| Stage variables per stage, key length, value length | 100, 64, 512 | No | Yes |
| Access log template size | 3 KB | No | Yes |
| Integration timeout | 30 s HTTP, 29 s WebSocket | No | Yes |
| Custom domains per account per Region | 120 | Yes | README |
| VPC links per account per Region, subnets per link | 10, 10 | Yes | README |
| Mapping path length | 300 | No | Yes |

Pages: <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-quotas.html>,
<https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-execution-service-websocket-limits-table.html>,
<https://docs.aws.amazon.com/apigateway/latest/developerguide/limits.html>.

## Failure modes

| Failure | Symptom | Alarm | Operator action |
| --- | --- | --- | --- |
| Key policy lacks K1 | Log group creation fails (`AssociateKmsKey`) | None (apply error) | Add K1 to the key policy and re-apply. |
| WebSocket stage with logging and no account CloudWatch role | Stage creation fails (CloudWatch Logs role ARN not set in account settings) | None (apply error) | Set `aws_api_gateway_account.cloudwatch_role_arn` for the Region, or set `logging.enabled = false`, and re-apply. |
| Lambda permission missing or wrong account | 500 from routes or authorizer | `http_5xx`, `ws_execution_error` | The module grants in-account functions; cross-account functions are rejected at plan when the ARN is known, and at apply when it is unknown at plan. |
| Backend slow or failing | 5xx, high integration latency | `http_5xx`, `integration_latency_p99`, `ws_integration_error` | Check the backend and the access log. |
| Throttling | 429 to clients | `http_4xx`, `ws_client_error` | Raise stage throttling or the account quota. |
| VPC link inactive or unhealthy | 5xx on private routes | `http_5xx` | Check the link state and the load balancer's security group ingress from `vpc_link_security_group_ids`. |
| Caller role not yet propagated | Apply error on integration or authorizer | None | Re-run apply. |

## AWS references

- HTTP API vs REST: <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-vs-rest.html>
- Throttling: <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-throttling.html>
- Custom domains, TLS policy, mutual TLS, API mappings: <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-custom-domain-names.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-custom-domain-tls-version.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-mutual-tls.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-mappings.html>
- JWT and Lambda authorizers: <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-jwt-authorizer.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-lambda-authorizer.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-websocket-api-lambda-auth.html>
- Integrations: <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-develop-integrations-lambda.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-develop-integrations-private.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-develop-integrations-aws-services.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-vpc-links.html>
- Routes and CORS: <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-develop-routes.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-cors.html>
- Logging and metrics: <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-logging.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/websocket-api-logging.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-metrics.html>, <https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-websocket-api-logging.html>
- CloudWatch Logs encryption: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html>
- Confused-deputy prevention: <https://docs.aws.amazon.com/apigateway/latest/developerguide/cross-service-confused-deputy-prevention.html>
- AWS Backup feature availability: <https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html>
- Well-Architected security and reliability pillars: <https://docs.aws.amazon.com/wellarchitected/latest/security-pillar/welcome.html>, <https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/welcome.html>
