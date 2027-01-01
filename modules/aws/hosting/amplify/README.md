# AWS Amplify Hosting Module

Hosts a static website or single-page app, such as React, Vue, Angular or plain HTML. **Your CI/CD builds the site and uploads the
finished files; Amplify only serves them**, worldwide and with HTTPS. AWS runs everything behind it: you need no S3 bucket and no
CloudFront distribution.

With only the required inputs you get an app with the branch `main`, ready for the first upload.

> **Good to know:** at the end of 2026 AWS released a new Amplify ("Gen 3") and recommends it for new web apps. The Terraform provider
> does not support it yet (checked with 6.75.0). This module creates **Amplify Hosting**, which AWS still supports.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each website. Its branches can be the environments |
| Price while idle | None. You pay for storage and traffic |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `domains[*].certificate_arn` | `security/acm` `arn` | Your own certificate, in `us-east-1`. Without it AWS makes one |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

No other module takes an output of this one yet.

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `alarms.create` | `false` | `true` | `true` | `true` |

One app for each environment keeps the rights of the pipelines apart. The DNS records in `dns_records` go to `network/route53/zone`. Redirects and security headers are the same everywhere.

## Architecture & Managed Resources

```mermaid
flowchart LR
  ci[Your CI/CD] -->|uploads the files| branch["aws_amplify_branch.this[name]"]
  statements[deploy_statements] -->|rights| ci
  app[aws_amplify_app.this] --> branch
  rules[redirects, custom_headers] --> app
  branch --> domain["aws_amplify_domain_association.this[domain]"]
  domain --> visitors[Visitors]
  app -->|metrics| alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_amplify_app.this` | Always | `description`, `redirects`, `custom_headers`, `cache_by_cookies` |
| `terraform_data.headers` | With `custom_headers` | `custom_headers` |
| `aws_amplify_branch.this["<name>"]` | One per entry | `branches` |
| `aws_amplify_domain_association.this["<domain>"]` | One per entry | `domains` |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | When asked | `alarms` |

The app is named `<application>-<environment>-<name>`.

### Choosing inputs

| You need | Use |
| --- | --- |
| Your own domain | `domains` |
| dev, staging and prod | One call for each, see [Several environments](#several-environments) |
| A preview of the next version, next to the live one | A second entry in `branches` |
| Every address of a single-page app to work | `redirects = [{ source = "/<*>", target = "/index.html", status = "404-200" }]`, as the **last** rule |
| Security headers | `custom_headers` |
| An open page that keeps working during a deployment | `branches[*].skew_protection` |

### Several environments

**Call the module once for each environment.** Redirects, headers and alarms belong to the whole app, so each environment gets its own, and
a mistake in dev cannot touch prod.

| Environment | Call | Domain |
| --- | --- | --- |
| prod | `environment = "prod"` | `example.com` with `{ "" = "main", www = "main" }` |
| staging | `environment = "staging"` | `staging.example.com` with `{ "" = "main" }` |
| dev | `environment = "dev"` | `dev.example.com` with `{ "" = "main" }` |

Use `branches` only for more versions **inside** one environment, such as `next.example.com`.

### Redirects and rewrites

The first rule that fits wins, so order matters. `<*>` stands for the rest of the path.

| You want | `source` | `target` | `status` |
| --- | --- | --- | --- |
| Always `www` | `https://example.com` | `https://www.example.com` | `301` |
| A moved page | `/old` | `/new` | `301` |
| A moved folder | `/docs/<*>` | `/help/<*>` | `301` |
| Another start page for a country | `/` | `/de` | `302`, with `condition = "<DE>"` |
| An API under the same domain, without CORS | `/api/<*>` | `https://api.example.com/<*>` | `200` |
| A page for "not found" | `/<*>` | `/404.html` | `404` |
| A single-page app | `/<*>` | `/index.html` | `404-200` |

A `source` with a domain takes no path. `301` is for ever: browsers remember it. Try a new rule with `302` first.

### Headers

Amplify takes the headers as a map that starts with `customHeaders`, but gives back only the list inside it. So the run that changes them sends the map,
and `terraform_data.headers` keeps the time of that run. Every later plan is empty.

When such a run fails after `terraform_data.headers` and before the app, the next one says `top level must be key value pairs`. Send them again:

```bash
terraform apply -replace='module.<name>.terraform_data.headers[0]'
```

### Deploy from your CI/CD

1. Give the role of your CI/CD the output `deploy_statements`, as in the [complete example](examples/main.tf).
2. Build the site, and zip **the contents** of the output folder, not the folder itself:

   ```bash
   npm ci && npm run build
   (cd dist && zip -qr ../site.zip .)
   ```

3. Upload it and start the deployment. `APP_ID` is the output `id`:

   ```bash
   aws amplify create-deployment --app-id "$APP_ID" --branch-name main > deployment.json
   JOB_ID=$(jq -r .jobId deployment.json)
   curl -fsS -T site.zip "$(jq -r .zipUploadUrl deployment.json)"
   aws amplify start-deployment --app-id "$APP_ID" --branch-name main --job-id "$JOB_ID"
   ```

4. Wait for the result, so that the pipeline fails when the deployment fails:

   ```bash
   aws amplify get-job --app-id "$APP_ID" --branch-name main --job-id "$JOB_ID" --query job.summary.status --output text
   ```

To go back, deploy the ZIP of the last good version again. Settings such as the address of an API go into the files at build time.

### Fields of a branch

| Field | Default | Meaning |
| --- | --- | --- |
| `stage` | `null` | `PRODUCTION`, `BETA`, `DEVELOPMENT` or `EXPERIMENTAL`. Only a label |
| `description` | `null` | Shown in the console |
| `display_name` | The name of the branch | Start of the address at Amplify |
| `skew_protection` | `false` | An open page keeps its version during a deployment |
| `performance_mode` | `false` | Caches longer. A new version may show up to 10 minutes later |
| `ttl_seconds` | `null` | How long browsers keep content |

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Not needed: the website is public. A domain whose zone is in another account needs the `dns_records` there |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. Visitors everywhere are served from close by with one app |
| Copy it to other Regions | Not supported by AWS, and rarely needed: AWS serves the site worldwide |

### Argument coverage

Every argument of the three resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_amplify_app` | `name`, `tags` | Built from the name and `tags` |
| | `description`, `custom_headers` | Same name |
| | `cache_config`, `custom_rule` | `cache_by_cookies`, `redirects` |
| | `platform` | Always `WEB`, for static sites |
| `aws_amplify_branch` | `branch_name` | Key of `branches` |
| | `description`, `display_name`, `stage` | Same name in `branches` |
| | `enable_performance_mode`, `enable_skew_protection`, `ttl` | `performance_mode`, `skew_protection`, `ttl_seconds` in `branches` |
| | `enable_auto_build` | Always off: your CI/CD builds |
| `aws_amplify_domain_association` | `domain_name`, `sub_domain` | Key and `subdomains` of `domains` |
| | `certificate_settings`, `wait_for_verification` | `certificate_arn`, `wait_for_verification` in `domains` |
| All | `region` | Not an input: the Region of the provider |

**Not covered on purpose:**

| What | Why |
| --- | --- |
| Git connection: `repository`, `enable_branch_auto_build`, `enable_branch_auto_deletion`, webhooks | Your CI/CD builds and uploads. Amplify needs no access to your code |
| Builds by Amplify: `build_spec`, `job_config`, `environment_variables`, `framework`, `iam_service_role_arn`, `enable_notification` | The same. Settings of the site go into the files when your CI/CD builds them |
| Branches from Git: `enable_auto_branch_creation`, `auto_branch_creation_config`, `auto_branch_creation_patterns`, `enable_auto_sub_domain` | They need a Git connection. Each version is an entry of `branches`, and each address one of `subdomains` |
| Previews: `enable_pull_request_preview`, `pull_request_environment_name` | They need a Git connection too. Use a second entry in `branches` |
| Server-side rendering (`WEB_COMPUTE`), `compute_role_arn` | This module is for static files. AWS does not support uploads without Git for it |
| `access_token`, `oauth_token`, `basic_auth_credentials`, `enable_basic_auth` | The token or password would be in the Terraform state. See [What this module cannot set](#what-this-module-cannot-set) |
| `aws_amplify_backend_environment`, `backend_environment_arn` | It belongs to Amplify Gen 1, which ends on 2027-05-01 |

### What this module cannot set

The Terraform provider has no safe argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| A password for a branch | Console, "Access control" | Use it for dev and staging |
| Firewall (AWS WAF) | [`network/waf`](../../network/waf/README.md) with `scope = "cloudfront"`, a provider in us-east-1 and `association_arns = { site = module.website.arn }` | Turn it on for a shop or a login. Amplify takes a price for each month for it, on top of WAF |

### What Terraform does not show

- What is deployed, and whether a deployment worked. Your CI/CD and the console show it.

## Security & Compliance Guardrails

- **The website is public.** That is what it is for. Everything in the uploaded files can be read by everybody, so never put a secret in
  them, also not in a variable of the build.
- **No secret reaches the Terraform state.** There is no input for tokens and passwords.
- `deploy_statements` allow only deployments to this app, no change of its settings. Give each environment its own role.
- `cache_by_cookies = false` shares one cached page between visitors. That is right for static files. It is wrong if a rewrite sends
  requests to an API with a login.
- Amplify always uses HTTPS.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | AWS encrypts the app with its own key. There is no KMS setting. |
| Encryption in transit | Always HTTPS. |
| Deletion protection | AWS has no such switch. |
| Backup | Not applicable: your CI/CD can deploy every version again. |
| High availability | Served worldwide, managed by AWS. |
| Logging | Amplify always writes access logs and keeps them until the app is deleted. AWS has no setting to turn them off or to keep them shorter. You find them in the console. They cannot go to CloudWatch Logs. |
| Alarms | Off by default: `alarms = { create = true }`. See [Alarms](#alarms). |
| IAM | No role: Amplify needs none. `deploy_statements` are for the role of your CI/CD. |
| Public access | Public on purpose. |
| Secrets | None. |
| Cost | You pay for stored files and traffic. Nothing piles up in CloudWatch. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources was deprecated in the provider, the module used none of their deprecated arguments, and Amplify Hosting
was on none of the AWS maintenance, sunset or shutdown lists. Only Amplify Gen 1 is ending.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A single-page app with prod and dev. Prod has two versions, two domains, redirects and alarms. GitHub Actions deploys each environment with
its own role. All names and IDs are placeholders.

- `example.com` has its zone in Route 53 of this account, so Amplify writes the DNS records itself. For `example.org` create the
  records from the output.
- For GitLab use its `provider_arn` and `subjects`, see `security/iam/role`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `description` | What the app is for. | `string` | `null` | No |
| `custom_headers` | HTTP headers, as YAML that starts with `customHeaders`. | `string` | `null` | No |
| `redirects` | List of `{ source, target, status = "302", condition = null }`, in this order. See [Redirects](#redirects-and-rewrites). | `list(object({...}))` | `[]` | No |
| `cache_by_cookies` | `false` ignores cookies in the cache. | `bool` | `true` | No |
| `branches` | Name to a branch, see [Fields of a branch](#fields-of-a-branch). At most 50. | `map(object({...}))` | `{ main = {} }` | No |
| `domains` | Domain to `{ subdomains, certificate_arn = null, wait_for_verification = true }`. `subdomains` is a prefix to a branch, `""` is the domain itself. | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the app. Needed for `aws amplify` commands. | No |
| `arn` | ARN of the app, for `association_arns` of `network/waf`. | No |
| `branch_urls` | Branch to its address at Amplify. | No |
| `dns_records` | Domain to `{ certificate, subdomains }`: records to create when the zone is not in Route 53 of this account. | No |
| `deploy_statements` | IAM statements for the role of your CI/CD, for `inline_policies` of `security/iam/role`. | No |
| `alarm_arns` | Alarm key to ARN. Empty when alarms are off. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | Renames the app in place |
| Name of a branch | **Deletes the branch and its files**, and creates an empty one |
| Name of a domain | Replaces it. The domain is down until the DNS records work |
| Everything else | In place, also `redirects` and `custom_headers` |
| Destroying the module | **The website is gone at once**, with its access logs |

### Alarms

| You want | Set in `alarms` |
| --- | --- |
| All alarms | `create = true` |
| No alarms | Nothing, or `create = false` |
| All but one | `disabled = ["server_errors"]` |
| Another limit | `thresholds = { server_errors = 5 }` |
| A message | `sns_topic_arn`. The topic **and its KMS key** must allow `cloudwatch.amazonaws.com`, as in the [complete example](examples/main.tf) |

| Key | Goes off when | Default threshold |
| --- | --- | --- |
| `server_errors` | This many answers with 5xx in 5 minutes | 10 |
| `client_errors` | This many answers with 4xx in 5 minutes | None: only with a threshold |
| `latency` | The slowest 10% of the requests need this many **seconds** to the first byte | None: only with a threshold |
| `requests` | This many requests in 5 minutes. Finds bots before the bill does | None: only with a threshold |

Two of three periods must be bad. The alarms are for the whole app: AWS has no metrics for one branch.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| "Welcome", or an empty page after the first apply | Nothing is deployed yet | [Deploy from your CI/CD](#deploy-from-your-cicd) |
| "Access Denied" after a deployment | The ZIP has the folder, not its contents | Zip from inside the output folder |
| A single-page app shows 404 after a reload | No rule for unknown addresses | Add the last rule of [Redirects](#redirects-and-rewrites) |
| A redirect does nothing | An earlier rule fits first | Change the order |
| The apply waits a long time at a domain | The DNS records do not exist yet | `wait_for_verification = false`, apply, and create `dns_records` |
| A certificate is refused | It is not in `us-east-1`, or does not have the domain | Create it there with `security/acm` |

### Sandbox test

`tests/sandbox` creates an app with two branches and four alarms. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It costs a few cents and leaves nothing behind. It hosts no files and works in any Region with Amplify.
- It does not test domains or a deployment.

## AWS References

- Deploy without Git: <https://docs.aws.amazon.com/amplify/hosting/userguide/manual-deploys.html>
- Redirects and rewrites: <https://docs.aws.amazon.com/amplify/hosting/userguide/redirect-rewrite-examples.html>
- The new Amplify and Hosting compared: <https://docs.aws.amazon.com/amplify/latest/userguide/amplify-gen3-vs-amplify-hosting.html>
- Metrics: <https://docs.aws.amazon.com/amplify/hosting/userguide/monitoring-with-cloudwatch.html>
- Quotas: <https://docs.aws.amazon.com/amplify/hosting/userguide/quotas-chapter.html>
