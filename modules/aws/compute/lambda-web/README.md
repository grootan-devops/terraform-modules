# AWS Lambda Web Function Module

A web app or API on Lambda: your normal HTTP server in Node.js or Python, with an HTTPS address, without servers to look after. It grows with the traffic and goes down to zero.

With only the required inputs you get the app in one release, one address named `live` that only takes requests signed with IAM, encryption with your key, and a role without rights.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each web app or API in Node.js or Python |
| Price while idle | None |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `revisions[*].code.bucket` | `storage/s3/standard` `ready` | The code as a file. `ready` waits for the bucket policy |
| `network.subnet_ids` | `network/vpc` `subnet_ids` | Only when it needs something private |
| `network.security_group_ids` | `network/security-group` `id` | Where it may connect to |
| `callers[*].role_arns` | `security/iam/role` `arn` | Who may call it |
| `callers[*].cloudfront_distribution_arns` | `network/cloudfront` `arn` | Users from the internet, only through CloudFront and its web ACL |
| `execution_role.inline_policies` | `database/dynamodb` `writer_policy_json`, `storage/s3/standard` `writer_policy_json`, `database/dsql` `connect_policy_json` | What the code may use. Any output that ends with `_policy_json` fits |
| `kms_key_arn` | `security/kms` `arn` | Encrypts code, settings and logs |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

No other module takes an output of this one yet.

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `logs.create` | `true` | `true` | `true` | `true` |
| `logs.retention_in_days` | `3` | `14` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

`endpoints[*].max_environments` limits the cost: about 2 in dev, 5 in uat, and what the load test shows in preprod and prod. Move prod to a new revision with `weights`, step by step.

## Architecture & Managed Resources

```mermaid
flowchart LR
  client[Client or CloudFront] -->|HTTPS| endpoint["aws_lambdaweb_function_endpoint.this[label]"]
  policy["aws_lambdaweb_resource_policy.this"] -->|callers| endpoint
  endpoint -->|weights| revision["aws_lambdaweb_function_revision.this[label]"]
  revision --> function["aws_lambdaweb_function.this"]
  code[storage/s3/standard] -->|code| revision
  key[security/kms] -->|kms_key_arn| revision
  role[module.execution_role] --> revision
  revision -->|network| connector["aws_lambdacore_network_connector.this"] --> vpc[network/vpc]
  revision --> logs[module.log_group]
  endpoint --> alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_lambdaweb_function.this` | Always | The name and `tags` |
| `aws_lambdaweb_function_revision.this["<label>"]` | One per entry | `revisions` |
| `aws_lambdaweb_function_endpoint.this["<label>"]` | One per entry, `live` by default | `endpoints` |
| `aws_lambdaweb_resource_policy.this` | Off | `callers` |
| `module.execution_role` ([`security/iam/role`](../../security/iam/role/README.md)) | Unless `execution_role.arn` is set | `execution_role`, `logs.create` |
| `aws_lambdacore_network_connector.this`, `module.connector_role` | Off | `network` |
| `module.log_group["central"]`, `["local"]` ([`observability/cloudwatch/log-group`](../../observability/cloudwatch/log-group/README.md)) | Off | `logs` |
| `aws_cloudwatch_log_group.other_region["<Region>"]` | Off, one per other Region | `logs`, `endpoints[*].regions` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms` |
| `terraform_data.region` | Always | Keeps the Region in the names of the roles |

### When to use it

| You have | Use |
| --- | --- |
| A web app or API in Node.js, with many short requests | This module |
| Code that reacts to events, queues or times, or another language | `compute/lambda` |
| A container, WebSockets, or more than 2 vCPU and 2 GB for one copy | `compute/ecs` |

AWS fixes these: ARM processors with 2 vCPU and 2 GB for each environment, 512 MB of code, at most 15 minutes for a request, no WebSockets. Python 3.15 is a preview and not for production.

### What your app needs

- It starts from `index.js` at the top of the `.zip`, or from the file in `environment_variables = { AWS_LAMBDA_NODEJS_ENTRYPOINT = "dist/index.js" }`.
- **It must listen on the host and port in `AWS_LAMBDA_HTTP_ENDPOINT`** (`host:port`), which Lambda sets. On another port every request fails, although the revision is `Active`.
- Libraries with native code are built for Linux on arm64.

### New releases

**AWS never changes a revision.** A new release is a new one with a new ID, also when only a setting changes. The module does the steps in this order, so the app has no break and the address stays:

1. Make the new revision and wait until it is active. If this fails, the old one goes on serving.
2. Move the traffic of the endpoints.
3. Delete the old revision.

| You want | Do |
| --- | --- |
| Release at once | Change `code.key` (or `code.version_id`) of your label |
| Release slowly | Add a second label, and set `weights = { v1 = 90, v2 = 10 }`. Raise it step by step, and then remove `v1` |
| Test without users | A second endpoint with `weights = { v2 = 100 }` |
| Go back | Put the old weights or the old `code` back. With both labels it takes only the change of the weights |

- **A new file under the same key is not noticed.** Give every release its own key, such as `web/1.4.0.zip`.
- AWS says `Active` also when your server does not start. Send a request to the address after each release.
- **In a pipeline:** upload the `.zip`, and run Terraform with the new key as a variable. Do not make revisions with the AWS CLI: endpoints of this module do not follow them, and AWS deletes the oldest unused ones above 50.
- Keep the `.zip` in the bucket while a revision uses it. When it is gone, the revision fails for good.

### Who can call it

The address is always on the internet; AWS has no private one. What counts is who gets an answer:

| You want | Do |
| --- | --- |
| Only your own apps (default) | Give their roles `invoke_policy_json` |
| A role or account of others | `callers`, and the same right in their own policy |
| A whole organization | `callers` with `organization_id` |
| Everybody, such as a public site | `public = true` on the endpoint. **Your app must then check who it is** |
| Your own domain, a cache or a firewall | CloudFront in front, see below |

**Who signs the requests** uses SigV4 for the service `lambda`, or SigV4A with the Region set `*` for `MultiRegion`, and always sends the header `X-Amz-Content-SHA256`. Without it AWS answers 403.

**CloudFront** can sign the requests, so that only your site gets in: an origin access control of type `lambda` with `signing_behavior = "always-amz-auth"`, and `callers` with `cloudfront_distribution_arns`. `network/cloudfront` signs with `always`, which AWS does not take for web functions, so it works today only with an endpoint that is `public`, as an origin of type `web`. Do not send the `Host` header of the visitor on.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `callers`, and `lambda:InvokeWebFunctionEndpoint` in the policy of the other role |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | `type = "MultiRegion"` (one address, the nearest Region answers) or `"PerRegion"` (one address each), with `regions`. It needs a multi-Region key, and cannot be used with `network` |

AWS offers web functions only in some Regions: look at "AWS Capabilities by Region" of AWS first. `MultiRegion` does not leave a broken Region out by itself.

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Fixed public addresses for outgoing traffic of the connector | `aws lambda-core update-network-connector` with `ElasticIpConfiguration` | Use a NAT gateway of `network/vpc` |
| Tags of the network connector | Not by the provider yet. CloudFormation can | - |
| Memory, processor type, runtime patch version | Fixed by AWS | - |

The docs of the provider name only `MicroVm` for a connector. The provider and AWS also take `WebFunction`, and this module uses it.

Not covered: the mode `LatestRevision`, because the old revision could then not be deleted safely; rights for other accounts to manage the function.

## Security & Compliance Guardrails

- Requests need an IAM signature, unless you set `public = true`.
- A policy for everybody is not possible: `callers` takes only names, accounts, an organization or a CloudFront site.
- The connector role can make network cards only in your subnets with your security groups.
- `environment_variables` are not for secrets. Read them with the role, for example from Secrets Manager.
- Protect against high cost: set `max_environments` and `requests_per_second` for a public endpoint.

### Key policy and bucket policy

**Lambda must be able to read the code.** Add this to the bucket, `policy_statements` in `storage/s3/standard`. The bucket needs versioning.

| Where | Who | Rights | Condition |
| --- | --- | --- | --- |
| Bucket | `lambda.amazonaws.com` | `s3:GetObject`, `s3:GetObjectVersion` | `aws:SourceArn` like `arn:aws:lambda:<region>:<account>:web-function/<name>/revision/*` |
| Key | `lambda.amazonaws.com` | `kms:Decrypt` | The same `aws:SourceArn` |
| Key, with `logs` | `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `aws:SourceAccount` or the log group |
| Key of the bucket, if it has one | `lambda.amazonaws.com` | `kms:Decrypt` | - |

Who runs Terraform needs `kms:DescribeKey`, `kms:GenerateDataKey` and `kms:Decrypt` on the key, read rights on the code and, with `network`, `lambda:PassNetworkConnector`. The provider makes the function through the Cloud Control API, so it also needs `cloudformation:CreateResource` and `cloudformation:GetResourceRequestStatus`. In other Regions each copy of the key needs its own policy.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. **A deleted endpoint loses its address for good.** |
| Backup and recovery | Nothing to back up: the code is in your bucket, with its versions. |
| KMS encryption | Your key by default for code and environment variables. `encryption = "aws_key"` uses the key of AWS. Never off. |
| Encryption in transit | Only HTTPS, with a certificate of AWS. |
| Logs | Off. With `logs.create` the module makes the log groups of Lambda, with 3 days and your key. |
| Alarms and alerts | Alarms off, see [Alarms](#alarms). AWS documents no events, so there are no `alerts`. |
| IAM | One role for the code, without rights by default. `execution_role`, `network.operator_policy_arns` and `permissions_boundary_arn` change them. |
| Public access | The address is on the internet, but only signed requests get in. `public = true` opens one endpoint. |
| High availability | More than one zone by AWS. The connector needs two zones. More Regions with `endpoints[*].regions`. |
| Secrets | None. |
| Cost | By requests, active CPU time, memory for as long as an environment runs, also between requests, and data transfer. Nothing when no environment runs: [prices](https://aws.amazon.com/lambda/pricing/). |

### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `<endpoint>_errors` | 5 answers 5xx in 5 minutes | Look at the logs, or go back to the last release |
| `<endpoint>_rate_limited` | 1 refused request | Raise `requests_per_second` |
| `<endpoint>_environments_limited` | 1 refused request | Raise `max_environments` |
| `<endpoint>_account_rate_limited`, `<endpoint>_account_vcpu_limited` | 1 refused request | Ask for more in Service Quotas |
| `<endpoint>_environments`, with `max_environments` | 80 percent of it | Raise it in time |
| `<endpoint>_client_errors`, `<endpoint>_requests` | Only with your threshold | Look at who calls |
| `memory` | 1843 of 2048 MB | Look for a leak, or lower `requests_per_environment` |

With more Regions, the alarms about refused requests and `environments` watch only the home Region. The metrics do not show the revision, so put your version into the logs.

### Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | A new function with new addresses |
| Label, `type` or `regions` of an endpoint | A new endpoint with a new address |
| `revisions`, `encryption`, `kms_key_arn`, log levels, `network` | New revisions, without a break |
| `public`, `weights` and limits of an endpoint | In place |

Keep an old key until no revision uses it.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

### Sandbox test

It has not run in AWS yet. It needs a `.zip` with a working app in a bucket of the sandbox account, whose policy allows Lambda for `web-function/web-sbx-dev-it/revision/*`:

```bash
terraform test -verbose -test-directory=tests/sandbox -var 'sandbox_code_bucket=<bucket>' -var 'sandbox_code_key=<key>'
```

It runs in `us-east-1`, and nothing stays behind.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Two releases with 10 percent of the traffic on the new one, a test address, callers of another account and of the organization, a way into the VPC, logs and alarms. `landing_page` is the smallest call, with a key of AWS. The `.zip` files must be in the bucket before the function is made: create the bucket first, or upload them from your pipeline.

These cannot be combined: `network` and an endpoint in more than one Region; `execution_role.arn` and the other fields of `execution_role`; `network.connector` and its other fields; `callers` for an endpoint that is `public`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name, at most 64 characters together. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. | `string` | `null` | With `customer_key` |
| `revisions` | Label to `{ code = { bucket, key, version_id }, runtime = "nodejs24.x", description, environment_variables = {}, timeout_seconds = 30, requests_per_environment = 64 }`. | `map(object({...}))` | `**Required**` | Yes |
| `endpoints` | Label to `{ public = false, weights = {}, type = "HomeRegion", regions = [], max_environments, requests_per_second, description }`. | `map(object({...}))` | `{ live = {} }` | No |
| `callers` | Label to one of `role_arns`, `account_ids`, `organization_id` and `cloudfront_distribution_arns`, with `endpoints = []`. | `map(object({...}))` | `{}` | No |
| `network` | `{ subnet_ids, security_group_ids, ipv6 = false, operator_policy_arns = [] }` or `{ connector = { version_arn } }`. | `object({...})` | `null` | No |
| `execution_role` | `{ managed_policy_arns = [], inline_policies = {} }` or `{ arn }`. | `object({...})` | `null` | No |
| `permissions_boundary_arn` | Boundary of the roles. | `string` | `null` | No |
| `logs` | `{ create = false, retention_in_days = 3, application_level = "INFO", system_level = "INFO" }`. | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the function. | No |
| `arn` | ARN of the function. | No |
| `endpoint_domain_names` | Label to host name, for an origin of `network/cloudfront`. Null for `PerRegion`. | No |
| `regional_domain_names` | Label to Region to host name, for `network/route53/zone`. | No |
| `endpoint_arns` | Label to ARN, for the policy of a caller. | No |
| `invoke_policy_json` | Policy for `inline_policies` of `security/iam/role`, for an app that calls the function. | No |
| `execution_role_arn` | Role of the code, for policies of buckets, keys and other resources. | No |
| `connector_version_arn` | Version of the network connector, for `network.connector` of another call. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |
