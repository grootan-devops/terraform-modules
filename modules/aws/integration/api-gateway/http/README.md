# AWS API Gateway HTTP and WebSocket Module

Creates one HTTP API or one WebSocket API in API Gateway: its routes, who may call them, one stage, and if you want your own domain,
logs and alarms.

**An API of this module can be reached from the internet.** AWS has no private HTTP or WebSocket API. So each route names who may
call it with `authorizer`, and `"none"` means everybody. With only the required inputs you get an HTTP API with the address that AWS
makes, without a limit of its own for the requests.

HTTP and WebSocket are in one module, because the stage, domain, limits, logs, alarms, functions and roles are the same. What works
with only one of them says so, and a wrong mix fails at plan.

### Architecture & Managed Resources

```mermaid
flowchart LR
  client[Clients] --> domain["aws_apigatewayv2_domain_name.this[0]"] -->|domain.base_path| stage[aws_apigatewayv2_stage.this]
  client --> stage --> route["aws_apigatewayv2_route.this[key]"]
  authorizers["authorizers, iam or none"] -->|authorizer| route
  route --> integration["aws_apigatewayv2_integration.this[key]"]
  integration -->|lambda| function[Your Lambda function]
  integration -->|url| web[HTTPS address]
  integration -->|private| link["aws_apigatewayv2_vpc_link.this[label]"] --> lb[ALB, NLB or Cloud Map in your VPC]
  integration -->|aws_service| role[module.service_role] --> service[Queue, event bus, stream or state machine]
  stage -->|access_logs| logs[module.access_log_group]
  stage -->|metrics| alarms[module.alarms] --> sns[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_apigatewayv2_api.this` | Always | `protocol`, `description`, `cors`, `ip_address_type`, `route_selection_expression`, `domain` |
| `aws_apigatewayv2_stage.this` | Always, one | `stage_name`, `throttling`, `detailed_metrics`, `access_logs`, `execution_logs` |
| `aws_apigatewayv2_route.this["<key>"]` and its integration | One for each route | `routes` |
| `aws_apigatewayv2_authorizer.this["<label>"]` | One for each entry | `authorizers` |
| `aws_lambda_permission.this["route <key>"]`, `["authorizer <label>"]` | One for each function | `create_permission` of `lambda` |
| `aws_apigatewayv2_vpc_link.this["<label>"]` | One for each entry | `vpc_links` |
| `module.service_role[0]` | With `aws_service` in a route | `role`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_apigatewayv2_domain_name.this[0]` | With `domain.create` | `domain` |
| `aws_apigatewayv2_api_mapping.this[0]` | With `domain` | `domain.base_path` |
| `aws_apigatewayv2_route_response`, `_integration_response`, `_model` | WebSocket only | `reply`, `response_template`, `message_schema` |
| `module.access_log_group[0]`, `module.execution_log_group[0]` | When turned on | `access_logs`, `execution_logs` |
| `module.alarms` | When turned on | `alarms` |

**AWS deploys each change itself** (`auto_deploy`), also when you remove a route. It is live some seconds after the apply. A deployment
that AWS refuses does not fail the apply, see [What Terraform does not show](#what-terraform-does-not-show).

#### HTTP, WebSocket or REST

| You need | HTTP | WebSocket | REST ([`api-gateway/rest`](../rest)) |
| --- | --- | --- | --- |
| Normal requests and answers | Yes | No | Yes |
| The server sends messages by itself | No | Yes | No |
| Check JWT of Cognito or others without a function | Yes | No | Yes |
| Load balancer in a VPC | Yes | Not in this module | Yes |
| Private API, only from your VPC | No | No | Yes |
| WAF | No | No | Yes |
| API keys, usage plans, limits for each customer | No | Not in this module | Yes |
| Resource policy, IP addresses, cache, check of the request body | No | Only `message_schema` | Yes |
| Price | Lower than REST | For messages and minutes | Higher than HTTP |

- Take HTTP first. Take REST for one of its rows with "No" here. See
  [the comparison of AWS](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-vs-rest.html).
- WAF is possible in front: put `network/cloudfront` with a web ACL before the API. The API can still be called directly, so let it
  check a header that only CloudFront sends, with a `lambda` authorizer.

#### Routes

The key is the method and path, such as `GET /orders/{id}`. `ANY` is every method, `/files/{proxy+}` everything below, and `$default`
everything that no other route takes. Each route has exactly one target:

| Target | Calls | Note |
| --- | --- | --- |
| `lambda = { arn }` | Your function, or an alias of it | The module lets the API call the function, only for this route |
| `url` | An `https://` address | `/orders/{id}` can be used in the address: `https://example.com/v1/{id}` |
| `private = { arn, ... }` | A listener of an ALB or NLB, or a Cloud Map service. HTTP only | Through a [VPC link](#vpc-link) |
| `aws_service = { action, arn, ... }` | An AWS service without a function | With a [role](#aws-services) |
| `mock = true` | Nothing, and answers itself. WebSocket only | For `$connect` without a function |

| Field | Meaning | Default |
| --- | --- | --- |
| `authorizer` | Label of `authorizers`, `iam` or `none`. HTTP: needed in every route. WebSocket: needed in `$connect`, and only there | None |
| `scopes` | The token needs one of them. Only with `jwt` | `[]` |
| `throttling = { rate, burst }` | Own limit of this route | `throttling` |
| `timeout_seconds` | 0.05 to 30, WebSocket 29 | The most |
| `method` | Method for `url` and `private` | `ANY`: that of the client. WebSocket: `POST` |
| `request_parameters` | Changes the request, such as `"overwrite:path" = "/v2"`. See [AWS](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-parameter-mapping.html) | `{}` |
| `response_parameters` | The same for the answer, by status code. HTTP only | `{}` |
| `reply`, `message_schema`, `response_template` | WebSocket only, see [WebSocket](#websocket) | Off |

A function gets the event in format 2.0, or 1.0 with WebSocket.

#### Who may call

| `authorizer` | Who | How |
| --- | --- | --- |
| Label with `jwt` | Users with a token of Cognito or another OpenID Connect provider. HTTP only | `issuer` and `audiences` |
| Label with `lambda` | Who your function allows | The function answers `{ "isAuthorized": true }`. With `simple_response = false`, and always with WebSocket, it answers an IAM policy |
| `iam` | Roles and users of AWS that sign the request | Give them `invoke_policy_json` |
| `none` | **Everybody on the internet** | |

**Cognito**, with [`security/cognito`](../../../security/cognito):

```hcl
authorizers = {
  users = {
    jwt = {
      issuer    = module.cognito.issuer_url
      audiences = [module.cognito.client_ids["web"]]
    }
  }
}
```

- API Gateway cannot tell an access token from an ID token. Set `scopes` to accept only access tokens.
- A `lambda` check runs for each request (`cache_seconds = 0`). With a cache, one answer counts for **all** routes with this
  authorizer. Add `context.routeKey` to `sources` to ask for each route.
- `sources` says where the token is: `header.<name>`, `querystring.<name>`, or `context.<name>`. The default is `header.Authorization`.
  A request without it gets 401, and the function does not run.
- A browser cannot send headers with a WebSocket. Take `querystring.<name>` there, with a token that is valid only for a short time.
- **`none` together with `aws_service` lets everybody write to your queue or start your state machine.** Use it only by intention.

#### AWS services

`action` has the same name as in IAM. `arn` is the only thing that the role may use.

| HTTP `action` | `arn` | `parameters` you need | You may add |
| --- | --- | --- | --- |
| `sqs:SendMessage` | Queue | `MessageBody`, and `MessageGroupId` for a FIFO queue | `DelaySeconds`, `MessageAttributes`, `MessageDeduplicationId`, `MessageSystemAttributes` |
| `sqs:ReceiveMessage` | Queue | | `AttributeNames`, `MaxNumberOfMessages`, `MessageAttributeNames`, `ReceiveRequestAttemptId`, `VisibilityTimeout`, `WaitTimeSeconds` |
| `sqs:DeleteMessage` | Queue | `ReceiptHandle` | |
| `sqs:PurgeQueue` | Queue | | |
| `events:PutEvents` | Event bus | `Detail`, `DetailType`, `Source` | `Resources`, `Time`, `TraceHeader` |
| `kinesis:PutRecord` | Stream | `Data`, `PartitionKey` | `ExplicitHashKey`, `SequenceNumberForOrdering` |
| `states:StartExecution` | State machine | | `Input`, `Name` |
| `states:StartSyncExecution` | Express state machine | | `Input`, `Name`, `TraceHeader` |
| `states:StopExecution` | State machine | `ExecutionArn` | `Cause`, `Error` |

- A value is a text or a part of the request, such as `$request.body`, `$request.body.id`, `$request.path.id` or `$request.header.x`.
- The module sets the queue, bus, stream, state machine and Region from `arn`. So a caller cannot choose another one.
- **Encrypted with your key?** Set `kms_key_arn`. The role then gets `kms:Decrypt` and `kms:GenerateDataKey` for this key, only
  through the service. A queue or key of another account must also allow `role_arn`.
- `events:PutEvents` takes the default bus or a classic custom bus. The newer custom bus has another endpoint, and AWS does not say that
  API Gateway can call it. So an ARN with `event-busv2` fails at plan. Send to it from a function.
- With WebSocket, `action` is any action of a service, and `body_template` is the body of the call. AWS describes this for
  [Step Functions](https://docs.aws.amazon.com/apigateway/latest/developerguide/websocket-api-step-functions-tutorial.html). Some
  services need more headers: set them in `request_parameters`, such as
  `"integration.request.header.Content-Type" = "'application/x-amz-json-1.1'"`.

#### VPC link

- `vpc_links` makes a link from your subnets and security groups. The groups must allow the way out to the listener, and the listener
  must allow them. This module makes no security group.
- One link serves many routes and APIs, and an account has only 10. Another API uses it with
  `vpc_links = { <label> = { existing = { id } } }`, from the output `vpc_link_ids`.
- The way to the listener is encrypted: `tls_server_name` is the name in its certificate. `plain_http = true` is for a listener without
  TLS.
- With your own `stage_name`, AWS puts the stage before the path. Remove it with `"overwrite:path" = "$request.path"`.
- API, link and load balancer must be in the same account. Without traffic for 60 days AWS pauses the link, and the first requests fail
  for some minutes.

#### WebSocket

- `$connect` runs when a client connects, `$disconnect` when it goes. A message goes to the route that its field `action` names, or to
  `$default`. Another field: `route_selection_expression = "$request.body.type"`.
- **AWS checks a client only when it connects.** After that every message of the client is allowed.
- `reply = true` sends the answer of the target back to the client. `response_template` is the answer of `mock` and `aws_service`.
- `message_schema` is a JSON schema (draft 4). AWS refuses other messages before they reach the target.
- To send messages at any time, give the role of your function `send_policy_json`, and use `send_url` as the endpoint of
  `PostToConnection`.
- AWS closes a connection after 10 minutes without messages, and always after 2 hours. The app must connect again.
- Logs need the CloudWatch role of the account in this Region first: `account-settings/api-gateway`, once for each account and Region.
  Without it the apply fails. HTTP APIs do not need it.

#### Your own domain

| You want | Set |
| --- | --- |
| A new domain for this API | `name` and `certificate_arn`, an ACM certificate in the same Region |
| Several APIs on one domain | One call makes the domain. The others set `create = false`, `name` and their `base_path` |
| Only clients with a certificate (mutual TLS) | `mutual_tls` with a file of the accepted certificate authorities in S3 |

- Make an alias record in Route 53 with `domain_target` and `domain_zone_id`. This module makes no DNS record.
- **The address that AWS made is turned off with your own domain**, so that nobody goes around it. `keep_default_endpoint = true`
  keeps it. With `mutual_tls` this is refused, because callers could then go around the certificate.
- To share one domain between a REST and an HTTP API, let the call of `api-gateway/http` make it. The REST call sets `create = false` and
  `base_path`, without `rules`. A domain made by `api-gateway/rest` takes no HTTP API.
- A WebSocket API cannot share a domain with HTTP or REST APIs, and its base path has no `/` in it.
- With mutual TLS and an imported certificate or one of a private CA, AWS also needs `ownership_certificate_arn`: a public ACM
  certificate for the same name.
- API Gateway does not check if a client certificate was revoked.

#### CORS

Needed only when a website on another domain calls the API from the browser. API Gateway answers `OPTIONS` itself.
With `$default` and an authorizer, add the route `OPTIONS /{proxy+}` with `authorizer = "none"`, as AWS describes in
[CORS](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-cors.html).

#### Key policy

The API stores no data. The key is only for the log groups, and must allow `logs.<region>.amazonaws.com` to use it for
`/aws/vendedlogs/api-gateway/<application>-<environment>-<name>/*`, and for `/aws/apigateway/*` with `execution_logs`. The
[complete example](#complete-production-example) has the statement.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `jwt`, `lambda` and `none` work from everywhere. For `iam` the other account uses a role in this account with `invoke_policy_json`, because AWS has no resource policy here. A function of another account: `create_permission = false`, and that account lets the API call it. A function in another Region works too. A queue of another account: its policy allows `role_arn` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a certificate and key of that Region |
| Copy it to other Regions | AWS has no copy. Call the module in each Region with the same domain name, and let Route 53 choose the Region |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it. The names leave out `aws_apigatewayv2_`.

| Resource | Argument | Input |
| --- | --- | --- |
| `api` | `name` | `application`, `environment`, `name` |
| | `protocol_type`, `cors_configuration`, `disable_execute_api_endpoint` | `protocol`, `cors`, `domain.keep_default_endpoint` |
| | `description`, `ip_address_type`, `route_selection_expression` | Same name |
| | `body`, `fail_on_warnings`, `target`, `route_key`, `credentials_arn`, `version`, `api_key_selection_expression` | Not used, see [Not covered](#not-covered) |
| `route` | `route_key`, `authorization_type`, `authorizer_id`, `authorization_scopes` | Key of `routes`, `authorizer`, `scopes` |
| | `request_models`, `model_selection_expression`, `route_response_selection_expression` | `message_schema`, `reply` |
| | `api_key_required`, `operation_name`, `request_parameter` | Not used |
| `integration` | `integration_type`, `integration_subtype`, `integration_uri`, `credentials_arn` | From `lambda`, `url`, `private`, `aws_service`, `mock` |
| | `connection_type`, `connection_id`, `tls_config` | `private` |
| | `integration_method`, `timeout_milliseconds`, `request_parameters`, `response_parameters` | `method`, `timeout_seconds`, and the same names |
| | `request_templates`, `template_selection_expression` | `aws_service.body_template` |
| | `payload_format_version` | 2.0 for HTTP functions, else 1.0 |
| | `content_handling_strategy`, `passthrough_behavior` | Not used |
| `integration_response`, `route_response`, `model` | `response_templates`, `schema`, keys | `response_template`, `message_schema`, `reply` |
| | `content_handling_strategy`, `response_models`, `model_selection_expression`, `description` | Not used |
| `authorizer` | `authorizer_type`, `jwt_configuration`, `authorizer_uri`, `identity_sources`, `enable_simple_responses`, `authorizer_result_ttl_in_seconds` | `authorizers` |
| | `authorizer_payload_format_version` | Always 2.0 with HTTP |
| | `authorizer_credentials_arn` | Not used |
| `stage` | `name`, `default_route_settings`, `route_settings`, `access_log_settings` | `stage_name`, `throttling`, `detailed_metrics`, `execution_logs`, `access_logs` |
| | `auto_deploy` | Always `true` |
| | `deployment_id`, `stage_variables`, `client_certificate_id` | Not used |
| `domain_name`, `api_mapping` | All | `domain`, `ip_address_type`. TLS is always `TLS_1_2`, routing always `API_MAPPING_ONLY` |
| `vpc_link` | All | `vpc_links` |
| All | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_apigatewayv2_deployment` | `auto_deploy` replaces it. With that resource, a removed WebSocket route stays live, because Terraform makes the new deployment before it deletes the route. The provider docs name `auto_deploy` only for HTTP APIs, but its code sends it for both, and [the chat example of AWS](https://docs.aws.amazon.com/apigateway/latest/developerguide/websocket-api-chat-app.html) uses it |
| `aws_apigatewayv2_routing_rule` | AWS allows it only for REST APIs. See [`api-gateway/rest`](../rest) |
| More than one stage, `stage_variables` | All stages share the routes and functions. Call the module once for each environment |
| `body` with OpenAPI, `fail_on_warnings`, and quick create (`target`, `route_key`, `credentials_arn`) | `routes` is the one way to write routes |
| API keys for WebSocket (`api_key_required`) | The value of a key would be in the Terraform state |
| `AppConfig-GetConfiguration` | AWS deprecated this action. Use the AppConfig extension in a function |
| Format 1.0 for HTTP functions | 2.0 is the newer one |
| A VPC link for WebSocket | The provider supports it only for HTTP APIs. Use a function in the VPC |
| `authorizer_credentials_arn` | The function allows the API itself, without a role |
| `client_certificate_id`, `content_handling_strategy`, `passthrough_behavior`, `request_parameter`, `operation_name`, `version`, and more than one template or answer for each route | Seldom needed. Do it in a function |
| Security groups, DNS records, certificates, functions, queues | They belong to other modules. This one takes their ARN or ID |

#### What this module cannot set

The Terraform provider has no argument for this setting (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Deploy a WebSocket API without a check of its schemas (`disableSchemaValidation`) | `aws apigatewayv2 update-api --disable-schema-validation` | Leave it off, and correct the schema |

#### What Terraform does not show

- A deployment that AWS refused after the apply, for example because of a wrong `message_schema`. The old version then stays live. Look
  with `aws apigatewayv2 get-stage --api-id <id> --stage-name <stage>` at `LastDeploymentStatusMessage`.

### Security & Compliance Guardrails

- **Every route says who may call it.** An HTTP route, or `$connect`, without `authorizer` fails at plan.
- **Only encrypted addresses.** TLS 1.2 and 1.3, the newest policy that AWS has for these APIs. `url` must be `https://`.
- **No request limit by default.** Only the limit of the account counts, and one busy API can use it up for all others. For an API that
  everybody can call, set `throttling = { rate = 100, burst = 200 }`. This also limits the cost of an attack.
- Without `throttling` the module writes the normal account limit of AWS on the stage: 10,000 and 5,000, or 2,500 and 1,250 in smaller Regions.
  The provider would send 0 otherwise. **When AWS raised the limit of your account, set `throttling` yourself.**
- **Rights only for the given ARNs.** The role has no `*`, except for the executions of one state machine in `states:StopExecution`.
- The trust policy of the role has no `aws:SourceAccount`: AWS says that API Gateway does not send it, and the calls would fail. See
  [confused deputy](https://docs.aws.amazon.com/apigateway/latest/developerguide/cross-service-confused-deputy-prevention.html).
- `execution_logs.full_messages` writes whole messages into the log. Leave it off when people send personal data.
- The scanner `trivy` wants access logs (`AWS-0001`). They are a choice here, so the code skips this rule on the stage.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. A delete removes the API and its address at once |
| Backup and recovery | Not supported by AWS Backup. Apply the code again; the address that AWS makes is then a new one, your own domain stays the same |
| KMS encryption | The API stores no data. The log groups use your key by default, `aws_key` as a choice |
| Encryption in transit | Always TLS 1.2 or 1.3. In the VPC too, unless `private.plain_http = true` |
| Logs | `access_logs`, and `execution_logs` for WebSocket. Off by default, 3 days |
| Alarms and alerts | `alarms`, off by default. No `alerts`: the metrics show the same problems |
| IAM | One role for the routes with `aws_service`, only for their ARNs, with `managed_policy_arns` and `permissions_boundary_arn`, or your own with `role` |
| Public access | **Public by nature.** `authorizer` in each route decides who gets an answer |
| High availability | More than one zone, managed by AWS. A VPC link needs subnets in two zones |
| Secrets | None. A key or token of a caller is checked in your function |
| Cost | A price for each request, or for messages and minutes with WebSocket. Nothing while nobody calls. `detailed_metrics`, logs and alarms cost more. See [prices](https://aws.amazon.com/api-gateway/pricing/) |

#### Logs

Each access log line is JSON with the route, status, address of the client and the error of the target. `format` changes it, see
the fields for [HTTP](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-logging-variables.html) and
[WebSocket](https://docs.aws.amazon.com/apigateway/latest/developerguide/websocket-api-logging.html).

| Log | Log group |
| --- | --- |
| `access_logs` | `/aws/vendedlogs/api-gateway/<application>-<environment>-<name>/http-access` |
| `execution_logs` | `/aws/apigateway/<API ID>/<stage>`. AWS gives this name; that it is this one is not confirmed in the AWS docs |

#### Alarms

Off by default. Each one looks at 5 minutes. Those without a default exist only with an entry in `thresholds`.

| Key | Protocol | Fires at | Default |
| --- | --- | --- | --- |
| `server_errors` | HTTP | Errors of the API or its target | 5 |
| `latency` | HTTP | Time of the slowest 1 percent, in milliseconds | 5000 |
| `client_errors` | HTTP | Refused requests | None |
| `requests` | HTTP | All requests | None |
| `integration_errors` | WebSocket | Errors of the target | 5 |
| `execution_errors` | WebSocket | The API could not call the target | 1 |
| `backend_latency` | WebSocket | Time of the slowest 1 percent of the targets, in milliseconds | 5000 |
| `client_errors` | WebSocket | Refused messages | None |
| `connections` | WebSocket | New connections | None |
| `messages` | WebSocket | Messages in both directions | None |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and API Gateway HTTP and WebSocket APIs were not on the AWS lists of retired services.

## Usage Examples

### Minimal Working Example

Only roles and users of AWS with `execute-api:Invoke` can call this API.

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

module "orders_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"

  routes = {
    "GET /orders" = {
      lambda     = { arn = "arn:aws:lambda:us-east-1:111122223333:function:list-orders" }
      authorizer = "iam"
    }
  }
}
```

### Complete Production Example

1. `orders_api`: users sign in with Cognito, a worker puts jobs into a queue with IAM, `/stock` goes to a load balancer in the VPC, and
   `/weather` is open for everybody.
2. `partner_api`: partners need a client certificate and a key. It uses a function of another account and the VPC link of `orders_api`.
3. `chat_api`: a WebSocket API. `chat_function_role` is for your function `chat`, which sends messages to the clients.

Before the apply, the functions, certificates, load balancer, Cloud Map service, state machine, the two IAM policies and the files in S3
must exist, and `account-settings/api-gateway` for the logs of `chat_api`. All IDs are placeholders.

These cannot be combined: `role` with `managed_policy_arns` or `permissions_boundary_arn`, `kms_key_arn` with
`encryption = "aws_key"` or without logs, and `mutual_tls` with `create = false` or `keep_default_endpoint = true`.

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
  region       = "us-east-1"
  account_id   = "111122223333"
  functions    = "arn:aws:lambda:${local.region}:${local.account_id}:function"
  certificates = "arn:aws:acm:${local.region}:${local.account_id}:certificate"
  alarm_topic  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-api-alarms"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "api"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext",
        "kms:ReEncryptFrom", "kms:ReEncryptTo",
      ]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/api-gateway/shop-prod-*",
          "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/apigateway/*",
        ]
      }]
    }
  }

  service_principals = {
    alarms = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.alarm_topic }
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "api-alarms"
  kms_key_arn = module.kms.arn

  policy_statements = {
    CloudWatch = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "jobs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "jobs"
  kms_key_arn = module.kms.arn
}

module "cognito" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "login"

  clients = {
    web = {}
  }
}

module "orders_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders"
  description      = "Orders of the shop."
  tags             = { Team = "orders" }
  protocol         = "HTTP"
  stage_name       = "$default"
  ip_address_type  = "dualstack"
  detailed_metrics = true
  throttling       = { rate = 500, burst = 1000 }

  authorizers = {
    users = {
      jwt = {
        issuer    = module.cognito.issuer_url
        audiences = [module.cognito.client_ids["web"]]
        sources   = ["header.Authorization"]
      }
    }
  }

  routes = {
    "GET /orders" = {
      lambda     = { arn = "${local.functions}:list-orders:live" }
      authorizer = "users"
    }

    "POST /orders" = {
      lambda          = { arn = "${local.functions}:create-order:live" }
      authorizer      = "users"
      scopes          = ["aws.cognito.signin.user.admin"]
      throttling      = { rate = 20, burst = 40 }
      timeout_seconds = 10
    }

    "POST /jobs" = {
      authorizer = "iam"
      aws_service = {
        action      = "sqs:SendMessage"
        arn         = module.jobs.arn
        parameters  = { MessageBody = "$request.body" }
        kms_key_arn = module.kms.arn
      }
    }

    "ANY /stock/{proxy+}" = {
      authorizer = "users"
      private = {
        arn             = "arn:aws:elasticloadbalancing:${local.region}:${local.account_id}:listener/app/stock/50dc6c495c0c9188/0467ef3c8400ae65"
        vpc_link        = "main"
        tls_server_name = "stock.example.com"
      }
    }

    "GET /weather/{city}" = {
      url                 = "https://weather.example.com/v1/{city}"
      method              = "GET"
      authorizer          = "none"
      request_parameters  = { "append:header.x-request-id" = "$context.requestId" }
      response_parameters = { "500" = { "overwrite:statuscode" = "502" } }
    }
  }

  vpc_links = {
    main = {
      subnet_ids         = ["subnet-0a1b2c3d4e5f60718", "subnet-0b1c2d3e4f5061728"]
      security_group_ids = ["sg-0a1b2c3d4e5f60718"]
    }
  }

  cors = {
    allow_origins     = ["https://www.example.com"]
    allow_methods     = ["GET", "POST"]
    allow_headers     = ["authorization", "content-type"]
    expose_headers    = ["x-request-id"]
    allow_credentials = true
    max_age_seconds   = 600
  }

  domain = {
    name                  = "api.example.com"
    create                = true
    certificate_arn       = "${local.certificates}/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    base_path             = "orders"
    keep_default_endpoint = false
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/api-extra"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn
  access_logs = { create = true, retention_in_days = 30 }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["latency"]
    thresholds    = { server_errors = 10, client_errors = 200, requests = 100000 }
  }
}

module "worker_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "worker"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    call-orders-api = { json = module.orders_api.invoke_policy_json }
  }
}

module "partner_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner"

  authorizers = {
    partners = {
      lambda = {
        arn             = "${local.functions}:check-partner-key"
        sources         = ["header.X-Api-Key"]
        simple_response = true
        cache_seconds   = 60
      }
    }
  }

  routes = {
    "GET /orders/{id}" = {
      lambda     = { arn = "arn:aws:lambda:${local.region}:444455556666:function:partner-orders", create_permission = false }
      authorizer = "partners"
    }

    "GET /stock" = {
      authorizer = "partners"
      private = {
        arn        = "arn:aws:servicediscovery:${local.region}:${local.account_id}:service/srv-0a1b2c3d4e5f6071"
        vpc_link   = "orders"
        plain_http = true
      }
    }
  }

  vpc_links = {
    orders = { existing = { id = module.orders_api.vpc_link_ids["main"] } }
  }

  domain = {
    name            = "partners.example.com"
    certificate_arn = "${local.certificates}/3c4d5e6f-3c4d-4e5f-8a6b-3c4d5e6f7a8b"

    mutual_tls = {
      truststore_uri     = "s3://shop-prod-certificates/partners.pem"
      truststore_version = "3sL4kqtJlcpXroDTDmJ-rmSpXd3dIbrHY"
    }
  }
}

module "chat_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application                = "shop"
  environment                = "prod"
  name                       = "chat"
  protocol                   = "WEBSOCKET"
  route_selection_expression = "$request.body.action"

  authorizers = {
    ticket = {
      lambda = {
        arn     = "${local.functions}:check-chat-ticket"
        sources = ["querystring.ticket"]
      }
    }
  }

  routes = {
    "$connect"    = { lambda = { arn = "${local.functions}:chat" }, authorizer = "ticket" }
    "$disconnect" = { lambda = { arn = "${local.functions}:chat" } }

    "$default" = {
      mock              = true
      reply             = true
      response_template = jsonencode({ error = "Unknown action." })
    }

    "send" = {
      lambda = { arn = "${local.functions}:chat" }
      reply  = true
      message_schema = jsonencode({
        "$schema"  = "http://json-schema.org/draft-04/schema#"
        type       = "object"
        required   = ["text"]
        properties = { text = { type = "string", maxLength = 1000 } }
      })
    }

    "order" = {
      aws_service = {
        action        = "states:StartExecution"
        arn           = "arn:aws:states:${local.region}:${local.account_id}:stateMachine:chat-order"
        body_template = <<-EOT
          {
            "stateMachineArn": "arn:aws:states:${local.region}:${local.account_id}:stateMachine:chat-order",
            "input": "$util.escapeJavaScript($input.json('$'))"
          }
        EOT
      }
    }
  }

  domain = {
    name            = "chat.example.com"
    certificate_arn = "${local.certificates}/2b3c4d5e-2b3c-4d5e-9f60-2b3c4d5e6f70"
  }

  kms_key_arn    = module.kms.arn
  access_logs    = { create = true }
  execution_logs = { create = true, level = "ERROR", full_messages = false }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    thresholds    = { connections = 5000 }
  }
}

module "chat_function_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "chat-function"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    send-to-clients = { json = module.chat_api.send_policy_json }
  }
}

output "addresses" {
  description = "Address of each API, and the DNS names for the alias records in Route 53."
  value = {
    orders         = module.orders_api.url
    orders_target  = module.orders_api.domain_target
    partner        = module.partner_api.url
    partner_target = module.partner_api.domain_target
    chat           = module.chat_api.url
    chat_target    = module.chat_api.domain_target
    chat_send      = module.chat_api.send_url
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 90 characters | `string` | `**Required**` | Yes |
| `routes` | Route key to target and `authorizer`, see [Routes](#routes) | `map(object({...}))` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `description` | What the API is for | `string` | `null` | No |
| `protocol` | `HTTP` or `WEBSOCKET`. **A change replaces the API** | `string` | `"HTTP"` | No |
| `authorizers` | Label to `{ jwt = { issuer, audiences, sources } }` or `{ lambda = { arn, create_permission = true, sources, simple_response, cache_seconds } }`, see [Who may call](#who-may-call) | `map(object({...}))` | `{}` | No |
| `route_selection_expression` | WebSocket only: the field of a message that names the route | `string` | `null` (`$request.body.action`) | No |
| `cors` | HTTP only: `{ allow_origins, allow_methods = ["GET"], allow_headers = ["authorization", "content-type"], expose_headers, allow_credentials = false, max_age_seconds = 300 }` | `object({...})` | `null` | No |
| `stage_name` | Name of the stage. **A change replaces the stage** | `string` | `null` (`$default`, WebSocket `live`) | No |
| `throttling` | `{ rate, burst }`: requests a second and at once, for each route. `null` is no limit below the one of the account | `object({...})` | `null` | No |
| `detailed_metrics` | Metrics for each route. Costs money | `bool` | `false` | No |
| `ip_address_type` | `dualstack` (IPv4 and IPv6) or `ipv4`, for the API and its domain | `string` | `"dualstack"` | No |
| `domain` | `{ name, create = true, certificate_arn, ownership_certificate_arn, base_path, keep_default_endpoint = false, mutual_tls = { truststore_uri, truststore_version } }`, see [Your own domain](#your-own-domain) | `object({...})` | `null` | No |
| `vpc_links` | HTTP only: label to `{ subnet_ids, security_group_ids }` or `{ existing = { id } }`. **A change replaces the link** | `map(object({...}))` | `{}` | No |
| `role` | Your own role for `aws_service`: `{ arn }` | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Policy that limits the role of the module | `string` | `null` | No |
| `access_logs` | `{ create = false, retention_in_days = 3, format }` | `object({...})` | `{}` | No |
| `execution_logs` | WebSocket only: `{ create = false, level = "ERROR", full_messages = false, retention_in_days = 3 }` | `object({...})` | `{}` | No |
| `encryption` | Of the log groups: `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key for the log groups. Needed only with logs and `customer_key` | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled, thresholds }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the API | No |
| `arn` | ARN of the API | No |
| `url` | Address for the clients: your domain, or else the one of AWS. For the app and `network/cloudfront` | No |
| `domain_target` | DNS name for the alias record in `network/route53`. Null when this call creates no domain | No |
| `domain_zone_id` | Hosted zone ID for the same record. Null when this call creates no domain | No |
| `invoke_policy_json` | Calls the routes with `iam`. For `inline_policies` of `security/iam/role` | No |
| `send_policy_json` | WebSocket: sends messages to clients. For `inline_policies` of the role of your function. Null for HTTP | No |
| `send_url` | WebSocket: endpoint for `PostToConnection`, for the environment variables of your function. Null for HTTP | No |
| `role_arn` | Role that calls the AWS services, for the policy of a queue or key in another account. Null without `aws_service` | No |
| `vpc_link_ids` | Label to VPC link ID, for `vpc_links[*].existing` of another API | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `protocol` | **A new API with a new address** |
| `application`, `environment`, `name` | The API is renamed and keeps its address. The role and log groups are made again, and the old logs are lost |
| `stage_name` | **A new stage.** The address of AWS changes, your own domain does not. Requests fail for a moment |
| Key of a route | The route is made again |
| Target of a route | A new integration first, then the route moves, then the old one goes |
| `subnet_ids`, `security_group_ids` | A new VPC link first, then the routes move. It takes some minutes |
| `domain.name` | **A new domain.** Change the DNS record too |
| `domain` added | The address of AWS stops at once, before your DNS record is live. Use `keep_default_endpoint = true` for the move |
| `domain` removed | The address of AWS works again |

#### Move from the older module

The older `integration/api-gateway` had `integrations`, `routes`, `stages`, `custom_domains` and more as separate maps, and was never
released with HTTP APIs. The new inputs make new resources. The API itself can be imported by its ID to keep its address.

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| 403 `Forbidden` | Wrong or missing rights with `iam`, a missing scope, or a wrong client certificate | Check `invoke_policy_json`, `scopes` or the truststore |
| The address of AWS stopped working | `domain` turns it off | Use your domain, or `keep_default_endpoint = true` |
| 401 `Unauthorized` | Token missing, expired, or of another client | Compare `iss`, `aud` or `client_id` of the token with `authorizers` |
| 404 `Not Found` | No route for the method and path | Add the route, or `$default` |
| 429 `Too Many Requests` | `throttling`, or the limit of the account | Raise it, or let the client try again |
| 500 `Internal Server Error` | The API may not call the function, or its answer is wrong | `integrationErrorMessage` in the access logs |
| 503 or no answer in time with `private` | Security group, unhealthy target, or a paused VPC link | Look at the target group and the state of the link |
| `CloudWatch Logs role ARN must be set` | Logs of a WebSocket API without the role of the account | `account-settings/api-gateway` first |
| The function policy is too large | One permission for each route, and the policy of a function has a limit | Use fewer routes such as `ANY /{proxy+}`, or `create_permission = false` and one permission of your own |

#### Quotas

| Limit | HTTP | WebSocket | Can be raised |
| --- | --- | --- | --- |
| Requests a second in the account and Region, all APIs together | 10,000, burst 5,000; fewer in some Regions | The same | Yes |
| New connections a second | | 500 | Yes |
| Routes | 300 | 300 | Yes |
| Integrations, one for each route here | 300 | 300 | Only WebSocket |
| Size | 10 MB | 128 KB, in frames of 32 KB | No |
| Time for an answer | 30 seconds | 29 seconds | No |
| Authorizers | 10 | 10 | Yes |
| VPC links in the account and Region | 10 | | Yes |

See the lists for [HTTP](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-quotas.html),
[WebSocket](https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-execution-service-websocket-limits-table.html) and
the [account](https://docs.aws.amazon.com/apigateway/latest/developerguide/limits.html).

#### Sandbox test

`tests/sandbox` creates an HTTP API with every kind of route but `private`, calls it, and removes all options. Then it creates a
WebSocket API, sends messages, removes a route, and checks that the route does not answer any more. How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses only `us-east-1`. The routes are open to the internet while it runs.
- A KMS key stays in "Pending deletion" for 7 days.
- It does not test a VPC link, your own domain, mutual TLS, another account or Region, or logs of a WebSocket API.

## AWS References

- HTTP APIs: https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api.html
- WebSocket APIs: https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-websocket-api.html
- JWT: https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-jwt-authorizer.html
- Function as a check: https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-lambda-authorizer.html
- AWS services: https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-develop-integrations-aws-services-reference.html
- VPC link: https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-vpc-links-v2.html
- Domain and base path: https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-mappings.html
- Mutual TLS: https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-mutual-tls.html
- TLS: https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-ciphers.html
- Limits: https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-throttling.html
- Send messages: https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-how-to-call-websocket-api-connections.html
