# Serverless API blueprint

An API for a website or phone app: a function, a table and a login for users. **It costs almost nothing while nobody uses it**, and it
grows by itself. No network, no servers and no password for the database.

```mermaid
flowchart LR
  user((User)) -->|HTTPS, token| api
  subgraph app[app layer]
    api["integration/api-gateway/http"] --> function["compute/lambda"]
    cert["security/acm"] --> api
    dns["network/route53/zone"] --> api
  end
  subgraph data[data layer]
    login["security/cognito"]
    table["database/dynamodb"]
    topic["integration/sns: alarms"]
  end
  login -->|issuer_url, client_ids| api
  function -->|writer_policy_json| table
```

Each layer has its own KMS key and its own state.

## Start

You need: an AWS account with a hosted zone in Route 53. The blueprint [`account`](../account/README.md) makes the zone.

1. Make the project with [`new.py`](../new.py), and set the values that it lists.
2. `cd envs/dev/data && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account. With
   `alarm_email`, click the link in the mail.
3. `cd ../app && terragrunt apply`. The function has a starter that answers every request with an error.
4. Release your code: see [`compute/lambda`](../../modules/aws/compute/lambda/README.md). With `pipeline_role_arns` your pipeline does it.

## What the code gets

| What | Where |
| --- | --- |
| Name of the table | `TABLE_NAME`. Keys are `pk` and `sk`. The index `by_type` finds all items with the same `type` |
| Who asks | `event.requestContext.authorizer.jwt.claims`. API Gateway has checked the token already |

The handler is `index.handler` for Node.js and `lambda_function.handler` for Python: set `handler` in `stacks/app` when yours has another name. For links to files in S3 read
[this](../../modules/aws/storage/s3/standard/README.md#links-for-uploads-and-downloads) first.

Every route needs a login, except `GET /health`. Change `routes` and `public_routes` in `stacks/app`.

## Users and mail

- `self_sign_up` in `project.hcl` is `false`: an administrator invites the users. **Set `true` for an app that anybody may join.** Then mail
  must come from your own domain, because Cognito alone sends only a few mails a day: add
  [`integration/ses/sending`](../../modules/aws/integration/ses/sending/README.md) in the data layer, and `email` of the login.
- Users sign in with a password. An authenticator app is optional, and your app offers it. For staff, or data of others, make it a must:
  `sign_in = { mfa = "required" }` of the login, see [Second factor](../../modules/aws/security/cognito/README.md#second-factor).
- `website_origins` in `env.hcl` names the websites whose browsers may call the API. A phone app needs none.

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl),
[prod](envs/prod/env.hcl). That is limits for reading, writing and requests, days of backups, how long logs stay,
alarms, traces, and `protect` (only dev can be destroyed). Low limits in the lower environments stop a loop in the code from becoming expensive.

**The same everywhere:** login for each route, HTTPS, encryption with your keys, roles with only the rights they need, and logs.

AWS runs all of it in several zones at no extra price. The function is the smallest that runs well in every environment: for quicker answers raise
`memory_size` in `function` of `env.hcl`, such as to 1024.

## What costs money while nobody uses it

Two keys and the alarms by the month. All else is paid by use.

## What is not here

- **A web firewall.** An HTTP API cannot have one. Put [`network/cloudfront`](../../modules/aws/network/cloudfront/README.md) with
  [`network/waf`](../../modules/aws/network/waf/README.md) in front, or take
  [`api-gateway/rest`](../../modules/aws/integration/api-gateway/rest/README.md).
- Work that takes longer than 30 seconds: add the blueprint [`worker`](../worker/README.md).
- Services of the whole account: the blueprint [`account`](../account/README.md).

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers.
