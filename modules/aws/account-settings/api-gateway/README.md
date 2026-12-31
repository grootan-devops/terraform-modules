# AWS API Gateway Account Settings Module

Gives API Gateway a role so that it can write the logs of REST and WebSocket APIs to CloudWatch. AWS keeps this setting once for each account
and Region. **Call it once per account and Region**, before you turn on logs in
[`integration/api-gateway/rest`](../../integration/api-gateway/rest/README.md).

With only the required inputs you get the role with the policy that AWS made for this. It writes no log by itself: each API turns on its
own logs. HTTP APIs and APIs without logs do not need it.

**The first apply replaces the role that is set now, for all APIs of the Region.** Destroy does not bring it back.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account and Region, before the first log of a REST or WebSocket API |
| Price while idle | None |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `role.arn` | `account-settings/api-gateway` `role_arn` | The role of another Region: IAM is global, so one is enough |

## Used by

| Output | Goes to |
| --- | --- |
| `role_arn` | `account-settings/api-gateway` `role.arn` |

## Values by environment

It knows no dev or prod.

## Architecture & Managed Resources

```mermaid
flowchart LR
  role[security/iam/role] -->|cloudwatch_role_arn| account[aws_api_gateway_account.this]
  account --> apis[All REST and WebSocket APIs of the Region]
  apis -->|access and execution logs| logs[CloudWatch Logs]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_api_gateway_account.this` | Always | `role` |
| `module.role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | Always, unless you bring your own | `role`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |

The setting waits for the role and its policy (`depends_on`), because AWS checks the permissions when it is set.

### Destroy and changes

| Change | Effect |
| --- | --- |
| `terraform destroy` | The setting is empty. **No API of the Region can write logs to CloudWatch**, and turning logs on fails |
| Another `application`, `environment` or `name` | A new role. For a moment logs can be missing |
| `role` | In place |

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Not supported by AWS: the role must be in the same account |
| Create it in another Region | One call for each Region. The role works in all Regions, so the second call can take it: `role = { arn = module.<first>.role_arn }` |
| Copy it to other Regions | Not supported by AWS: every Region has its own setting |

### Argument coverage

Every argument of `aws_api_gateway_account` in `hashicorp/aws` v6.75.0. `id` is deprecated and not used.

| Argument | Input |
| --- | --- |
| `cloudwatch_role_arn` | `role` |
| `region` | Not an input: the Region of the provider |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it |
| --- | --- |
| Requests each second of the account, for all APIs together | Service Quotas in the console, "Throttle rate" of API Gateway |

## Security & Compliance Guardrails

- The role trusts only `apigateway.amazonaws.com`, in your account.
- **The trust has no condition for the account.** API Gateway does not send `aws:SourceArn` or `aws:SourceAccount` when it takes on this role,
  and AWS says that logs stop when you add them.
- **The AWS policy allows all log groups** (`Resource: *`). AWS checks for its permissions, and the names of the log groups of execution logs come
  from AWS. Limit it with `permissions_boundary_arn` if you must.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for this setting. See [Destroy and changes](#destroy-and-changes) |
| Backup and recovery | Nothing to back up: the code is the copy |
| KMS encryption | Nothing is stored here. Each API encrypts its own log groups |
| Encryption in transit | All calls to AWS use HTTPS |
| Logs | Makes no log group. CloudTrail records every change |
| Alarms and alerts | None. AWS has no metric for this setting |
| IAM | One role, with your policies and boundary, or your own role |
| Public access | None |
| High availability | A Regional setting, managed by AWS |
| Secrets | None |
| Cost | Free. The logs of the APIs cost money |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 the arguments in use
were not deprecated, and the feature was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Two Regions with one role, and an API that writes logs. The policy `platform-boundary` must exist.

An API with logs in the same run needs `depends_on`, as here. In its own stack it does not. An own `role` cannot be combined with
`managed_policy_arns` or `permissions_boundary_arn`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the role name. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of `<application>-<environment>-<name>` | `string` | `**Required**` | Yes |
| `tags` | Extra tags of the role, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `role` | `{ arn }` of your own role, in the same account | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Limit for the role of the module | `string` | `null` | No |

## Outputs Specification

AWS gives this setting no ID and no ARN of its own.

| Name | Description | Sensitive |
| --- | --- | --- |
| `role_arn` | Role that writes the logs, for `role` of a call in another Region | No |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `The role ARN does not have required permissions configured` | The role or its policy is too new, or an own role lacks permissions | Apply again. For an own role, attach `AmazonAPIGatewayPushToCloudWatchLogs` |
| The same for a new account or Region | AWS STS is turned off for the Region | Turn it on in the account settings of IAM |
| Two stacks change the role again and again | Two calls for the same account and Region | Keep one |

### Quotas

One role for each account and Region.

### Sandbox test

`tests/sandbox` makes the role and sets it. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **It replaces the role of the Region, and empties the setting at the end.** Use a Region where no API writes logs.
- Nothing stays behind. It does not check that logs arrive.

## AWS References

- Logs of REST APIs: <https://docs.aws.amazon.com/apigateway/latest/developerguide/set-up-logging.html>
- Roles without `aws:SourceArn`: <https://docs.aws.amazon.com/apigateway/latest/developerguide/cross-service-confused-deputy-prevention.html>
