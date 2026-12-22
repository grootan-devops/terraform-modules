# Changelog

All notable changes to `modules/aws/integration/appsync` are recorded here. Releases use the
module's own SemVer tag. Breaking changes and resource recreation are listed explicitly
(standard 05).

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: AppSync GraphQL API (`aws_appsync_graphql_api`) with a schema from text or a file,
  authentication modes (Cognito user pools, IAM, API key, OIDC, Lambda authorizer), request and
  field logging to a KMS-encrypted log group (`observability/cloudwatch/log-group`), X-Ray,
  data sources (Lambda, DynamoDB, OpenSearch, HTTP, Aurora Data API, EventBridge, NONE) with one
  least-privilege role each (`security/iam/role`, permissions boundary passed through), pipeline
  functions, unit and pipeline resolvers, optional API cache, optional custom domain and its
  association, and optional alarms (`server_errors`, `client_errors`, `latency`) through
  `observability/cloudwatch/alarm`.
- Plan-time validation for every input, with one negative test per validation block.

### Notes

- The module creates no API keys: `aws_appsync_api_key` stores the key in state and the provider
  has no write-only argument for it.
- Recreation: changing `api.visibility` replaces the API (new ID and URIs). Renaming a
  `data_sources`, `functions` or `resolvers` key, or an alarm key, recreates that object. Changing
  `application`, `environment` or `name` replaces the roles and alarms.
