# Mobile app blueprint

A phone app and a website with one GraphQL API, a login and a SQL database, and an admin page for your staff. **No servers and no database
password**, and it grows by itself. The phone app asks for exactly the data that it shows.

```mermaid
flowchart LR
  user((User)) -->|HTTPS| site
  phone((Phone app)) -->|HTTPS, token| waf
  subgraph web[web layer]
    site["hosting/amplify: website"] -->|/admin/| admin["compute/lambda-web: admin page"]
  end
  subgraph api[api layer]
    waf["network/waf"] --> graph["integration/appsync/graphql"] --> function["compute/lambda: api"]
    migrate["compute/lambda: migrate"]
    cert["security/acm, network/route53/zone"] --> graph
  end
  subgraph data[data layer]
    door["network/vpc-endpoint"] --> db["database/dsql"]
    backups["storage/backup"] --> db
    login["security/cognito"]
    releases["storage/s3/standard: releases"]
  end
  subgraph network[network layer]
    vpc["network/vpc"] --- groups["network/security-group x2"]
    topic["integration/sns: alarms"]
  end
  site -->|token| waf
  admin -->|token of the staff| waf
  waf --> login
  function -->|user api| door
  migrate -->|admin| door
  releases --> admin
```

Each layer has its own KMS key and its own state.

## Start

You need: an AWS account with a hosted zone in Route 53. The blueprint [`account`](../account/README.md) makes the zone, the trail that the
alerts of the database need, and turns on Aurora DSQL in AWS Backup. Take a Region that has Aurora DSQL, Lambda web functions and Amplify.

1. Make the project with [`new.py`](../new.py), and set the values that it lists. `schema.graphql` in `stacks/api` is an example: put your own types there.
2. `cd envs/dev/network && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account. With
   `alarm_email`, click the link in the mail.
3. `cd ../data && terragrunt apply`. Then turn on point-in-time recovery, which Terraform cannot do yet:

   ```bash
   aws dsql update-cluster --identifier <database_id> --recovery-period-in-days <days>
   ```

   Do it **in every environment**. Take the same days as `keep_days` in `env.hcl`: 1 in dev, 7 in uat, 14 in preprod, 35 in prod.

4. `cd ../api && terragrunt apply`. Both functions have a starter that answers with an error. Release your code, first `migrate`, and start
   it: see [`compute/lambda`](../../modules/aws/compute/lambda/README.md). Then release `api`.
5. **Upload the admin page before the next apply**, under the name in `admin_release` of `env.hcl`:

   ```bash
   aws s3 cp admin.zip s3://<name of releases_bucket>/admin/1.5.0-dev.zip
   ```

6. `cd ../web && terragrunt apply`. It waits until the domain works.
7. Build the website and upload it: see [Deploy from your CI/CD](../../modules/aws/hosting/amplify/README.md#deploy-from-your-cicd). The app ID is the output `website_id`.
8. Make the first person of the staff in Cognito, and put them into the group `staff`.

## What your programs get and must do

### Phone app and website

| What | Where |
| --- | --- |
| Address of the API | Output `api_url` |
| Login | Output `login` of the data layer: `user_pool_id`, and the client `phone` or `website` in `client_ids` |

These values are no secrets. They go into the files when you build. Sign in with a library for Cognito, and send the token as `Authorization` with each request.

### Function `api`

It answers every field. AppSync has checked the token already.

| What | Where |
| --- | --- |
| Which field | `event.info.parentTypeName` and `event.info.fieldName` |
| Arguments | `event.arguments` |
| Who asks | `event.identity.sub`, and the groups in `event.identity.claims["cognito:groups"]` |
| Database | `DATABASE_HOST`, `DATABASE_NAME`, `DATABASE_USER`, port 5432, with TLS |

- **It must return only the data of the person who asks.** AppSync knows the groups, but not whose order it is.
- The password is a token that the [connectors of AWS](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/SECTION_connectors.html) make from the role.
- It must try again when a transaction fails with `40001`. That is normal for this database.
- It has 25 seconds, and reaches **only the database**, not the internet and no other service of AWS. For one more service add an endpoint of
  [`network/vpc-endpoint`](../../modules/aws/network/vpc-endpoint/README.md), a rule in both security groups, and the right in `inline_policies`.
- A new field goes into `schema.graphql` **and** into `fields` in `stacks/api/main.tf`.

### Function `migrate`

It connects as `admin` and changes the tables. It gets the same variables, and `API_USER` and `API_ROLE_ARN`. In its first run it makes the
user of the other function:

```sql
CREATE ROLE api WITH LOGIN;
AWS IAM GRANT api TO '<API_ROLE_ARN>';
```

After that it makes your schema and tables, and gives `api` its rights with `GRANT`. It must do no harm when it runs twice. Aurora DSQL does
not have everything of PostgreSQL: read [Is DSQL right for you](../../modules/aws/database/dsql/README.md#is-dsql-right-for-you) before you design the tables.

### Admin page

A normal web server in Node.js, in a `.zip` with `index.js` at the top. It must listen on the host and port in `AWS_LAMBDA_HTTP_ENDPOINT`.

| Variable | Value |
| --- | --- |
| `PAGE_URL` | Address of the page. All paths start with `/admin/` |
| `SIGN_IN_URL`, `CLIENT_ID`, `ISSUER_URL` | The sign-in page of Cognito, and who signs the tokens |
| `API_URL` | The GraphQL API |

- **Its address is public, and AWS checks nobody there: the page must check the login itself.** Send people to `SIGN_IN_URL` with the code flow
  and PKCE. They come back to `/admin/callback`. Check the token, and that it has the group `staff`.
- It has no right on the database. It calls the API with the token of the person, and AppSync refuses fields for the staff to all others. So
  a mistake in the page gives nobody more than their own rights.
- Put the token into a cookie with `HttpOnly`, `Secure` and `SameSite=Lax`, and answer with `Cache-Control: no-store`.
- A new release is a new file with a new name, a new `admin_release`, and `terragrunt apply` in `web`. The same name again changes nothing.

## Releases from your pipeline

With `pipeline_role_arns` in `env.hcl` you get three roles, and your pipeline takes them one after the other:

| Role | May |
| --- | --- |
| `deployer_role_arns` of the api layer, `migrate` | Release and start the function that changes the tables |
| `deployer_role_arns` of the api layer, `api` | Release the function of the API |
| `pipeline_role_arn` of the web layer | Release the website, and upload the admin page |

Change the tables first, and so that the old code still works with them. Phones keep an old app for months: never take a field out of the
schema that one of them still uses.

## Users and mail

- `self_sign_up` in `project.hcl` is `false`: an administrator invites the users. **Set `true` for an app that anybody may join.** Then mail
  must come from your own domain, because Cognito alone sends only a few mails a day: add
  [`integration/ses/sending`](../../modules/aws/integration/ses/sending/README.md) in the data layer, and `email` of the login.
- An authenticator app is optional. **Your staff should have one**: they see the data of all users. `sign_in = { mfa = "required" }` of the login makes it a
  must for everybody, see [Second factor](../../modules/aws/security/cognito/README.md#second-factor).

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl),
[prod](envs/prod/env.hcl). That is the number of zones, the limits of the admin page, how long backups and logs stay, alarms, traces,
and `protect` (only dev can be destroyed).

**The same everywhere:** login, the web firewall and its rules, HTTPS, encryption with your keys, a network without internet, a database that
only this network reaches, and logs.

## High availability and speed

Every environment, also prod, starts small: nothing of this is on until somebody asks for it. All of it costs more.

| prod lacks by default | Turn it on |
| --- | --- |
| The private door to the database in a second zone: when its zone fails, the API reaches no database | `network.endpoint_zones = 2` or 3 |
| A faster function of the API | A higher `memory_size` in `function`, such as 1024 |

## What costs money while nobody uses it

The private door to the database by the hour, in one zone. The web firewall, the keys and the alarms by the month. All else is paid by use.

## What to know

- **AWS Backup cannot back up a database that sleeps.** Then the alarm of the backups fires. Set `at` in `backup` to a time when somebody
  uses it. Point-in-time recovery of step 3 does not have this problem.
- The firewall blocks requests to the API above 8 KB, and an address that sends more than 2,000 requests in 5 minutes. For files make a bucket, and let the phone send
  them there with a [signed link](../../modules/aws/storage/s3/standard/README.md#links-for-uploads-and-downloads).
- The website itself is only files, and has no firewall. To add one, read
  [What this module cannot set](../../modules/aws/hosting/amplify/README.md#what-this-module-cannot-set) of Amplify.

## What is not here

- Messages to phones when the app is closed, and live updates. For live updates see
  [`appsync/events`](../../modules/aws/integration/appsync/events/README.md).
- Work that takes longer than 25 seconds: the blueprint [`worker`](../worker/README.md).
- The database in two Regions. **Decide that before the first apply**, AWS cannot change it later: see
  [Two Regions](../../modules/aws/database/dsql/README.md#two-regions).

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers.
