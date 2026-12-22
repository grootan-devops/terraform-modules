# Changelog

All notable changes to `modules/aws/integration/api-gateway` are recorded here. Releases are tagged
per module (standard 05).

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Breaking

- Rewritten for HTTP and WebSocket APIs (`aws_apigatewayv2_*`). The previous REST API resources
  (`aws_api_gateway_rest_api`, `aws_api_gateway_stage` and the module's own log group) are removed.
  REST is out of scope; a REST API would be a separate sibling module.
- Every resource is recreated on upgrade: the API, its stages, the access-log group and the alarms
  get new addresses and the API gets a new ID and default endpoint. No `moved` blocks are provided
  (standard 05). Plan the cut-over: update DNS aliases, CloudFront origins and Lambda permissions
  that pointed at the old API.
- New input shape: `api`, `authorizers`, `integrations`, `routes`, `stages`, `logging`,
  `custom_domains`, `vpc_links`, `websocket_models`, `deployment` and `alarms` objects.
  `kms_key_arn` is required (ARN form).
- Route `authorization.type` is required with no default; `NONE` is the explicit opt-in to
  unauthenticated access.
- `integrations[*].target` is replaced by typed target objects: `lambda = { invoke_arn }`,
  `http = { url }`, `load_balancer = { listener_arn }` and `cloud_map = { service_arn }` (plus the
  existing `aws_service`). The kind no longer depends on the ARN or URL, so targets created in the
  same apply plan without `for_each` errors.
- `stages` defaults to `{}`. On HTTP that still gives one `$default` stage under key `default`;
  WebSocket APIs must now set `stages` explicitly.
- `payload_format_version = "2.0"` is rejected on every integration except `lambda` (AWS accepts
  only 1.0 there). Stage names, stage variable names and stage variable values are checked against
  the AWS character sets.

### Added

- Typed JWT and Lambda authorizers, Lambda, HTTPS, private (ALB, NLB, Cloud Map) and AWS-service
  integrations. The integration kind comes from which typed target object is set (`lambda`, `http`,
  `load_balancer`, `cloud_map` or `aws_service`), never from the ARN or URL value.
- `aws_lambda_permission` for every Lambda integration and Lambda authorizer.
- Regional custom domains with TLS 1.2, optional mutual TLS, and API mappings; existing domains can
  be mapped only (`create = false`).
- VPC links (V2) with a default-deny security group and typed egress rules, or a referenced link.
  The security group uses `name_prefix` (`<application>-<environment>-<name>-vpc-link-<key>-`) so
  `create_before_destroy` replacements do not collide; the `Name` tag keeps the rendered name.
- WebSocket models, route responses and integration responses.
- One access-log group per API through `observability/cloudwatch/log-group`, encrypted with the
  caller's key, 90-day retention by default.
- Per-stage alarms through `observability/cloudwatch/alarm`, off by default.
- Plan-time validation for every rule in the README's validation table, each with a unit test.
- Same-account preconditions for custom domain certificates and the credentials roles of AWS-service
  integrations, WebSocket integrations and Lambda authorizers.
- The VPC link subnet check reads one `aws_subnets` per link (keyed by the `vpc_links` key) instead
  of one `aws_subnet` per subnet ID, so subnet IDs unknown at plan no longer break `for_each`.
- Composition test `tests/compositions/unknown-inputs` for inputs that are unknown at plan.
