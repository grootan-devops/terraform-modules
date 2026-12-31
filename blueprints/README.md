# Blueprints

Whole projects for common systems, wired from the modules, with values for dev, uat, preprod and prod. This makes one for you:

```bash
python3 blueprints/new.py web-app ../shop-infra --application shop --region eu-west-1 --envs dev,qa,prod --version 4.0.0
```

All environments may live in one account and one Region, or each in its own: see
[one account or several](../docs/terragrunt.md#one-account-or-several-one-region-or-several).

The tool adds what every project has, `root.hcl` and one folder for each layer of each environment, and lists the values that you must set, such
as the account and the domain. Then follow the `README.md` in the new project. How such a project is built:
[Terragrunt architecture](../docs/terragrunt.md).

| You build | Blueprint | It has |
| --- | --- | --- |
| An API for a website or phone app, with users and a table, without servers | [`serverless-api`](serverless-api/README.md) | API Gateway, Lambda, DynamoDB, Cognito, alarms |
| Work in the background, for new files, messages or at a time | [`worker`](worker/README.md) | S3, SQS, Lambda, schedules, alarms |
| Tables and reports from files, every night | [`data-lake`](data-lake/README.md) | S3, S3 Tables, Glue, Athena, a pipeline, alarms |
| An AI assistant that answers from your documents and uses your functions | [`ai-agent`](ai-agent/README.md) | Bedrock guardrail and knowledge base, AgentCore, S3, alarms |
| A web app or API in containers with a SQL database and file uploads | [`web-app`](web-app/README.md) | VPC, load balancer with HTTPS and WAF, ECS on Fargate, Aurora PostgreSQL, S3, secrets, alarms |
| A phone app and website with a GraphQL API, login, SQL database and admin page, without servers | [`mobile-app`](mobile-app/README.md) | Amplify, AppSync, Lambda, Aurora DSQL, Cognito, WAF, backups, alarms |
| Private databases and a search that projects pick from | [`databases`](databases/README.md) | PostgreSQL with a proxy, DocumentDB, Neptune, MemoryDB, DynamoDB with DAX, Keyspaces, OpenSearch, private endpoints, alarms |
| An inbox for documents that companies send by mail, with unsafe files opened in isolation | [`document-inbox`](document-inbox/README.md) | SES, Lambda and MicroVMs, S3, S3 Files, S3 Express, SQS, a VPC without internet, long-term logs, alarms |
| **A whole company in AWS**, or parts of it: a shop with EKS, events, AI, search, reports, a VPN to a warehouse and all the security around it | [`online-shop`](online-shop/README.md) | 67 modules in 12 layers. Big and expensive: take it as an example, or take layers away |
| Something that none of them fits | [`blank`](blank/README.md) | Only keys, a topic for alarms, states and environments. You add the modules |

**A blueprint is a head start and no limit.** What you need decides: take away the modules that you do not need, and add the ones that are missing.
The skill [`aws-tf-module-consumer`](https://github.com/grootan-devops/ai-skills/tree/main/aws-tf-module-consumer) says which start is the
nearest: ask it. How to add and take away: [Change a project](../docs/change-a-project.md).

These exist once, not for each environment:

| You need | Blueprint | It has |
| --- | --- | --- |
| The base of each AWS account: settings, security services, zone, images, logins of pipelines. **Start here** | [`account`](account/README.md) | IAM, S3, EC2, ECS and SMS settings, CloudTrail, Config, GuardDuty, Inspector, Security Hub, Route 53, ECR, users for programs outside AWS, license counters |
| **Several accounts and Regions that work together:** one organization, a shared network, one place for logs and backups, and prod in two Regions | [`many-accounts`](many-accounts/README.md) | Organization, transit gateway, IPAM, RAM, VPC peering, VPC Lattice, PrivateLink, Aurora and DynamoDB in two Regions, Global Accelerator, Security Lake |
| One firewall for the traffic of all VPCs | [`central-firewall`](central-firewall/README.md) | Transit gateway, AWS Network Firewall, one way to the internet, copies of traffic for an inspection tool |

**You need parts of two of them?** For one app of one team extend the nearest one with the stacks of the other: it stays one project. Two
systems that live apart are two projects, **each with its own `--application`**, such as `shop-api` and `shop-jobs`: names and states start
with it. What one gives to the other is an output, such as the queue of `worker`. **Yours is not here?** Take the nearest one, and add modules with "Connects to" in their READMEs.

## Rules

- **Security is the same in every environment.** A stack has no input that turns it off, and the gate refuses one.
- Environments differ only in `env.hcl`, and all of them have the same settings. What belongs to the code is in `project.hcl`.
- Each layer has its own state, and gets what it needs from the outputs of the layers before.
- A blueprint has only what is special about it: Terraform, its wiring and its values. **It has no programs and no tests.** Its README says what your programs get and must do. What every project has is in [`project/`](project).
- `python3 tests/verify_blueprints.py` makes a project from each blueprint, and applies every layer of every environment with mock answers. It never calls AWS. **It finds a role that sends
  or reads encrypted data without a key, and a log group that the key does not allow, but no other missing right:** read "Key policy" in the README of each module that you add, and give each role the `_policy_json` that its code needs.
- After you changed your own project, `python3 tests/verify_blueprints.py --project <folder>` does the same for it. It also refuses a `resource` block and any module that is not ours, and
  gives each layer the real rights of the layers before. `--report <file>` writes what each environment gets and what each role may do.
- An environment that comes later: `python3 blueprints/new.py add <folder> --envs uat`.
- Each project has an `AGENTS.md` with rules for AI tools: only our modules, and the AWS toolkit only reads.
- What AWS itself says about a blueprint shows only [a try in a sandbox account](../tests/blueprints/SANDBOX.md). No blueprint had one yet.

[Documentation index](../README.md#documentation)
