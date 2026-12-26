# Patterns

Whole projects for common systems, wired from the modules, with values for dev, uat, preprod and prod. This makes one for you:

```bash
python3 patterns/new.py web-app ../shop-infra --application shop --region eu-west-1 --envs dev,qa,prod --version 4.0.0
```

All environments may live in one account and one Region, or each in its own: see
[one account or several](../docs/terragrunt.md#one-account-or-several-one-region-or-several).

The tool adds what every project has, `root.hcl` and one folder for each layer of each environment, and lists the values that you must set, such
as the account and the domain. Then follow the `README.md` in the new project. How such a project is built:
[Terragrunt architecture](../docs/terragrunt.md).

| You build | Pattern | It has |
| --- | --- | --- |
| An API for a website or phone app, with users and a table, without servers | [`serverless-api`](serverless-api/README.md) | API Gateway, Lambda, DynamoDB, Cognito, alarms |
| Work in the background, for new files, messages or at a time | [`worker`](worker/README.md) | S3, SQS, Lambda, schedules, alarms |
| Tables and reports from files, every night | [`data-lake`](data-lake/README.md) | S3, S3 Tables, Glue, Athena, a pipeline, alarms |
| An AI assistant that answers from your documents and uses your functions | [`ai-agent`](ai-agent/README.md) | Bedrock guardrail and knowledge base, AgentCore, S3, alarms |
| A web app or API in containers with a SQL database and file uploads | [`web-app`](web-app/README.md) | VPC, load balancer with HTTPS and WAF, ECS on Fargate, Aurora PostgreSQL, S3, secrets, alarms |

These exist once, not for each environment:

| You need | Pattern | It has |
| --- | --- | --- |
| The base of each AWS account: settings, security services, zone, images, logins of pipelines. **Start here** | [`account`](account/README.md) | IAM, S3 and EC2 settings, CloudTrail, Config, GuardDuty, Inspector, Security Hub, Route 53, ECR |
| One firewall for the traffic of all VPCs | [`central-firewall`](central-firewall/README.md) | Transit gateway, AWS Network Firewall, one way to the internet |

**You need parts of two of them?** For one app of one team extend the nearest one with the stacks of the other: it stays one project. Two
systems that live apart are two projects, **each with its own `--application`**, such as `shop-api` and `shop-jobs`: names and states start
with it. What one gives to the other is an output, such as the queue of `worker`. **Yours is not here?** Take the nearest one, and add modules with "Connects to" in their READMEs.

## Rules

- **Security is the same in every environment.** A stack has no input that turns it off, and the gate refuses one.
- Environments differ only in `env.hcl`, and all of them have the same settings. What belongs to the code is in `project.hcl`.
- Each layer has its own state, and gets what it needs from the outputs of the layers before.
- A pattern has only what is special about it. What every project has is in [`project/`](project).
- `python3 tests/verify_patterns.py` makes a project from each pattern, and applies every layer of every environment with mock answers. It never calls AWS. It cannot see a missing right: read "Key policy" in
  the README of each module that you add, and give each role the `_policy_json` that its code needs.
- After you changed your own project, `python3 tests/verify_patterns.py --project <folder>` does the same for it.
- What AWS itself says about a pattern shows only [a try in a sandbox account](SANDBOX.md). No pattern had one yet.

[Documentation index](../README.md#documentation)
