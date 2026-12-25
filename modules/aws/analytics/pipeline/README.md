# AWS Data Pipeline Module

Put blocks from other modules together to one pipeline, like stages in GitLab CI: scrape, load, clean, sum up, tell the team. To change a block, change its line.

With only the required inputs you get a workflow that runs your stages in order, a role that may use only what the steps name, and never two runs at the same time. It has no server and costs nothing while it does not run.

**The module makes only the connection.** Functions, jobs, buckets and tables come from their own modules.

#### Blocks

| Step | Does | Waits for the end | Result in `$results.<stage>.<step>` |
| --- | --- | --- | --- |
| `lambda = { arn, payload }` | Runs a function: scraper, API, small change | Yes, 15 minutes at most | What the function returns |
| `glue_job = { name, arguments }` | Runs a Spark job: load, clean, join, check quality | Yes | `run_id`, `seconds` |
| `glue_crawler = { name }` | Finds new tables and columns | Yes, looks every 30 seconds | `status` |
| `athena = { query or saved_query, workgroup, database, catalog, parameters }` | Runs SQL on the tables | Yes | `query_id`, `scanned_bytes` |
| `redshift = { sql, database, workgroup or cluster, secret_arn }` | Runs SQL in Redshift | Yes, looks every 15 seconds | `statement_id`, `rows` |
| `batch = { job_queue_arn, job_definition_arn, ... }` | Runs a long or big job in a container | Yes | `job_id` |
| `ecs = { cluster_arn, task_definition_arn, ... }` | Runs one Fargate task | Yes | `task_arn` |
| `pipeline = { arn, input }` | Runs another pipeline or state machine | Yes | Its output |
| `http = { url, connection_arn, method, ... }` | Calls an API outside AWS, up to 60 seconds | Yes | `status`, `body` |
| `sns`, `sqs`, `event` | Sends a message | No | `message_id`, `event_id` |
| `approval = { topic_arn, message }` | Asks a person and waits | Yes, one day | What the person sends |
| `wait = { seconds }` | Waits | Yes | - |
| `aws_api = { service, action, arguments, statements }` | Any other AWS service, such as SageMaker or EMR | With `wait_for_result` | The answer of AWS |

| Trigger | Starts the pipeline when | `$input` |
| --- | --- | --- |
| `schedule` | The time comes | `input`, or `{ trigger = "<label>" }` |
| `s3` | A new file arrives. The bucket needs `notifications = { eventbridge = true }` | `input`, or the event: `$input.detail.object.key` |
| `event` | An event on the default bus fits `pattern` | `input`, or the event |
| `pipeline` | Another pipeline ended | `input`, or the event |
| `queue`, `stream` | Messages in SQS, or changes in DynamoDB or Kinesis | A list of the messages |
| None | You or an app starts it, with `start_policy_json` | What you send |

**Kinesis, Firehose and MSK are not steps.** They run all the time and bring data in next to the pipeline. The pipeline then works on what they stored.

#### Recipes

```hcl
stages = [
  { name = "extract", steps = { site = { lambda = { arn = module.scraper.alias_arn, payload = jsonencode({ page = "{% $item %}" }) }, for_each = { items = "{% $input.pages %}" } } } },
  { name = "clean", steps = { pages = { glue_job = { name = module.glue.job_names["pages"] } } } },
]
```

| You want | Do |
| --- | --- |
| Scrape many pages | The recipe above, with a `schedule` and `input = jsonencode({ pages = [...] })` |
| Work on each file that arrives | `triggers = { files = { s3 = { bucket = module.files.name, prefix = "landing/" } } }`, and give the job `"{% $input.detail.object.key %}"` as an argument |
| Copy a database every night | A `schedule` and a `glue_job` with a connection of `analytics/glue` |
| Work on changes of a DynamoDB table | `triggers = { changes = { stream = { arn = module.table.stream_arn } } }` |
| Two branches that do not wait for each other | Two pipelines. The second has `triggers = { first = { pipeline = { arn = module.first.arn } } }` |
| A person looks before gold | A stage with `approval` between silver and gold |
| Clean up or tell somebody after an error | A last stage with `run_on = "failure"`. It has `$error.stage`, `$error.name` and `$error.cause` |

### Architecture & Managed Resources

```mermaid
flowchart LR
  t[triggers] --> sched["module.schedules"] --> wf
  t --> rules["module.rules"] --> wf
  t --> pipes["module.pipes[label]"] --> wf
  stages[stages] -->|definition, access| wf["module.workflow"]
  wf --> blocks[Lambda, Glue, Athena, Batch, ECS and more]
  q[query] --> ath["module.query"]
  ath -->|writer_policy_json| pol["aws_iam_policy.athena"] --> wf
  ath -->|query_user_policy_json| people[security/iam/role]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `module.workflow` ([`integration/step-functions`](../../integration/step-functions/README.md)): state machine, role, logs, alarms, alerts | Always | `stages`, `overlap`, `timeout_minutes`, `role`, `execution_logs`, `alarms`, `alerts` |
| `module.schedules` ([`integration/eventbridge/scheduler`](../../integration/eventbridge/scheduler/README.md)) | With a `schedule` | `triggers` |
| `module.rules` ([`integration/eventbridge/rules`](../../integration/eventbridge/rules/README.md)) | With `s3`, `event` or `pipeline` | `triggers` |
| `module.pipes["<label>"]` ([`integration/eventbridge/pipe`](../../integration/eventbridge/pipe/README.md)) | One per `queue` and `stream` | `triggers` |
| `module.query` ([`analytics/athena`](../athena/README.md)) | Off | `query` |
| `aws_iam_policy.athena["<workgroup>"]` | With `athena` steps, not with an own `role` | `workgroups`, `query` |
| `terraform_data.region` | Always | Keeps the names of the policies |

#### Order

- Steps of one stage run at the same time. The next stage starts when all of them ended.
- A step that fails stops the pipeline, and AWS stops the other steps of its stage. AWS tries to stop a Glue, Batch or ECS job that already runs; a crawler and a Redshift statement go on.
- `on_failure = "continue"` goes on. The result is then `{ failed = true, error, cause }`, which a later `when` can test: `{% $results.extract.site.failed = true %}`.
- `retries` repeats a step, with double the wait each time. Errors such as "too many requests" are repeated 5 times also without it. **Use `retries` only for a step that may run twice**: a job that adds rows must first remove the ones of the last try.
- Failure stages never make a run green: it still ends as failed.

#### Values from step to step

Text between `{%` and `%}` is an expression in [JSONata](https://docs.aws.amazon.com/step-functions/latest/dg/transforming-data.html), in every text of a step, also inside `jsonencode({ ... })`.

| Name | Is |
| --- | --- |
| `$input` | What the trigger sent |
| `$results.<stage>.<step>` | The result of a step in a stage before. Not of the same stage |
| `$item` | The entry of the list, with `for_each` |
| `$error` | Only in failure stages |
| `$states.result` | The full answer of AWS, only in `output`. For `glue_crawler` and `redshift` it is a list with the result above as its one entry |
| `$states.context.Execution.Name` | The name of the run |

- **Big data does not go through here.** AWS allows 256 KB for all values of a step. Write files or tables, and pass their name. A Lambda without `payload` gets `input` and `results`: set `payload` when they are big.
- A value that does not exist is an error. Test it first: `{% $exists($input.day) ? $input.day : 'today' %}`.
- `output` changes what is kept, such as `{% $states.result.Payload.count %}`.
- Never put a secret into a step, `input` or a result: AWS shows them in the history of the run.

#### Runs at the same time

| `overlap` | A new run, while an older one works | Good for |
| --- | --- | --- |
| `wait` (default) | Waits, looks once a minute, and starts when all older ones ended | Nearly everything |
| `skip` | Ends at once as succeeded, with `skipped` as its result | A schedule that comes too often. **The file or event of this run is lost** |
| `allow` | Runs too | Steps that never touch the same data, and more than a few files each hour |

- Waiting counts for `timeout_minutes`. With hundreds of files in a row use `allow`, or a `schedule` that works on all new files at once.
- A run that was redriven counts from its first start.

#### Query section

`query = { create = true, access = { ... } }` makes an Athena workgroup, so that nobody sets up anything by hand: a place for results, a limit for each query, saved queries, and `query_user_policy_json` for the people. `athena` steps without `workgroup` run there too.

**Steps that write to S3 Tables need `query.encryption = "aws_key"`.** Athena refuses such a write when the results use your own key. This key is only for the results; the tables keep yours. The plan fails when it is forgotten.

A workgroup that exists goes into `workgroups`, with the policy for its data, such as `writer_policy_json` of `analytics/athena`.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Send an event to a bus here and use an `event` trigger. A step reaches another account only where its service allows it, such as a Lambda function, queue or topic with a policy |
| Create it in another Region | `providers = { aws = aws.<alias> }`. Jobs, workgroups and triggers must be in the same Region |
| Copy it to other Regions | One more call there. Runs and their history are not copied |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25: nothing of what the module offers is missing in the provider.

#### Not covered

| Left out | Reason |
| --- | --- |
| A free graph, as in Airflow | Terraform cannot turn any graph into a workflow. Split it into pipelines that start each other |
| A quality check as its own block | Step Functions cannot wait for a rule run of Glue. Check in the `glue_job`, as `analytics/glue` shows, or use `aws_api` |
| Lists with more than 40 entries at the same time, or thousands of entries | It needs a distributed Map, which cannot read `$input` and `$results`. Use a Glue or Batch job |
| ECS on own servers | Fargate and Fargate Spot fit jobs. Use `batch` for own servers |

#### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `application`, `environment`, `name` | A new pipeline. The history is lost, and running runs are stopped |
| `stages`, `overlap`, `timeout_minutes` | Changed in place. Runs that work keep the old steps |
| `triggers` | Only the trigger is made again |
| `query.create` to `false` | Fails while the workgroup has queries, unless `query.force_destroy = true` was applied before |

### Security & Compliance Guardrails

- The role may start only the jobs, functions and SQL places that `stages` names.
- Actions for which AWS allows no narrower resource: `batch:DescribeJobs`, and `redshift-data:DescribeStatement`, which is limited to own statements. `aws_api` takes your rights as you write them.
- `athena` steps have the rights of the policy of their workgroup. A long policy can pass the limit of 6,144 characters: use `*` for tables then.
- **Who gets the message of an `approval` can answer it**, if the person also has `approver_policy_json`. Send it to a topic for few people.
- Data in runs is encrypted with your key. A role that starts or reads runs needs rights on it only as `integration/step-functions` describes.

#### Key policy

With `security/kms` and `execution_logs`, `query` or alarms, the key needs statements for `logs.<region>.amazonaws.com`, `delivery.logs.amazonaws.com`, `cloudwatch.amazonaws.com`, and with `query.encryption = "customer_key"` for `encryption.athena.amazonaws.com`. The complete example has the first three; [`analytics/athena`](../athena/README.md#key-policy) has the last.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for a workflow. Data, jobs and functions are not touched by a destroy. The query section refuses it while it has queries |
| Backup | Nothing to back up: the code is the copy |
| Encryption | Your key by default, `encryption = "aws_key"` for the key of AWS |
| Encryption in transit | Always, by AWS |
| Logging | Off. AWS keeps the history of each run for 90 days. `execution_logs` writes it to CloudWatch, for 3 days |
| Alarms and alerts | Off. `alarms` for runs and for starts that failed, `alerts` for single runs |
| IAM | A role from your steps, with your boundary and policies, or your own role |
| Public access | None |
| High availability | Regional by AWS |
| Secrets | Only ARNs: `redshift.secret_arn`, and the connection of `http` |
| Cost | By [state change](https://aws.amazon.com/step-functions/pricing/), mostly 5 to 20 for a run and 3 for each minute of waiting for an older run, and the jobs themselves. No fixed price |

#### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `failed` | 1 run in 5 minutes | Open the run in the console: it shows the step and the error |
| `timed_out` | 1 run | Look at what took so long, or raise `timeout_minutes` |
| `throttled` | 1 time | Too many runs start at once |
| `slow`, only with a threshold in seconds | Your value | Look at the time of each step |

With `alarms.create` each trigger also gets the alarms of its module, and the query section those of `analytics/athena`, all to the same topic. `disabled` and `thresholds` are only for the runs.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: Step Functions, EventBridge and Athena are on none of the AWS lists of ending services. The definition of every block passed `asl-validator` 4.0.0, and all its expressions passed JSONata 2.3.3, both without AWS. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/pipeline?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  triggers = {
    nightly = { schedule = { expression = "cron(0 2 * * ? *)" } }
  }

  stages = [
    {
      name  = "extract"
      steps = { website = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:shop-dev-scraper:live" } } }
    },
    {
      name  = "clean"
      steps = { orders = { glue_job = { name = "shop-dev-lake-orders" } } }
    },
  ]
}
```

### Complete Production Example

A scraper for a list of pages, bronze and silver with Glue, gold with a saved query, a message, a message after an error, two triggers, and the query section with a role for analysts.

These cannot be combined: two blocks in one step; two kinds in one trigger; `input` and `queue` or `stream`; `query` and `saved_query`; `workgroup` and `cluster`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

locals {
  account_id = "111122223333"
  topic_arn  = "arn:aws:sns:eu-west-1:111122223333:shop-prod-orders"
  code       = "s3://shop-prod-code/orders"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:aws:logs:eu-west-1:${local.account_id}:log-group:/aws/glue/shop-prod-*",
          "arn:aws:logs:eu-west-1:${local.account_id}:log-group:/aws/lambda/shop-prod-*",
          "arn:aws:logs:eu-west-1:${local.account_id}:log-group:/aws/vendedlogs/step-functions/shop-prod-*",
        ]
      }]
    }

    tables = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:eu-west-1:${local.account_id}:bucket/shop-prod-orders/*"] }]
    }

    topic = {
      principals = { Service = ["events.amazonaws.com", "sns.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = [local.topic_arn] }]
    }
  }

  service_principals = {
    log-delivery = {
      service            = "delivery.logs.amazonaws.com"
      actions            = ["kms:Decrypt"]
      encryption_context = { SourceArn = "arn:aws:logs:eu-west-1:${local.account_id}:*" }
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:${local.account_id}:alarm:*" }

  policy_statements = {
    Alerts = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "orders-files"
  kms_key_arn   = module.kms.arn
  notifications = { eventbridge = true }
}

module "tables" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
  namespaces  = { bronze = {}, silver = {}, gold = {} }
}

module "scraper" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "scraper"
  runtime               = "python3.14"
  timeout               = 900
  kms_key_arn           = module.kms.arn
  environment_variables = { LANDING = "s3://${module.files.name}/landing/" }

  inline_policies = {
    write-landing = jsonencode({
      Version = "2012-10-17"
      Statement = [
        { Effect = "Allow", Action = ["s3:PutObject"], Resource = ["${module.files.arn}/landing/*"] },
        { Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = [module.kms.arn] },
      ]
    })
  }
}

module "glue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/glue?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn

  jobs = {
    bronze = {
      description = "Reads the landed pages and adds the load date"
      script      = "${local.code}/bronze.py"
      access = {
        read_s3       = ["${module.files.arn}/landing/"]
        table_buckets = { orders = { arn = module.tables.arn, write = ["bronze"] } }
      }
    }

    silver = {
      description = "Cleans, removes duplicates and checks the quality. Bad rows go to quarantine"
      script      = "${local.code}/silver.py"
      arguments   = { "--quarantine" = "s3://${module.files.name}/quarantine/" }
      access = {
        write_s3      = ["${module.files.arn}/quarantine/"]
        table_buckets = { orders = { arn = module.tables.arn, read = ["bronze"], write = ["silver"] } }
      }
    }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/pipeline?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "orders"
  tags         = { Team = "data" }
  encryption   = "customer_key"
  kms_key_arn  = module.kms.arn
  kms_key_arns = [module.kms.arn]

  overlap         = "wait"
  timeout_minutes = 720

  triggers = {
    nightly = {
      schedule = { expression = "cron(0 2 * * ? *)", timezone = "Europe/Berlin", flexible_window_minutes = 15 }
      input    = jsonencode({ pages = ["books", "music", "games"] })
    }

    partner = {
      s3      = { bucket = module.files.name, prefix = "partner/", suffix = ".csv" }
      input   = jsonencode({ pages = [] })
      enabled = true
    }
  }

  stages = [
    {
      name = "extract"
      steps = {
        website = {
          lambda     = { arn = module.scraper.alias_arn, payload = jsonencode({ page = "{% $item %}", run = "{% $states.context.Execution.Name %}" }) }
          for_each   = { items = "{% $input.pages %}", max_parallel = 5 }
          retries    = 3
          on_failure = "continue"
        }
      }
    },
    {
      name  = "bronze"
      steps = { orders = { glue_job = { name = module.glue.job_names["bronze"] }, retries = 1, retry_wait_seconds = 60 } }
    },
    {
      name  = "silver"
      steps = { orders = { glue_job = { name = module.glue.job_names["silver"], arguments = { "--run" = "{% $states.context.Execution.Name %}" } }, timeout_minutes = 60 } }
    },
    {
      name  = "gold"
      steps = { sales = { athena = { saved_query = "build sales", catalog = "s3tablescatalog/${module.tables.name}" } } }
    },
    {
      name = "tell"
      steps = {
        team = {
          sns  = { topic_arn = module.topic.arn, subject = "Orders are ready", message = "{% 'New sales in gold. Read: ' & $string($results.gold.sales.scanned_bytes) & ' bytes' %}" }
          when = "{% $not($results.extract.website.failed = true) %}"
        }
      }
    },
    {
      name   = "failed"
      run_on = "failure"
      steps  = { team = { sns = { topic_arn = module.topic.arn, subject = "Orders failed", message = "{% 'Stage ' & $error.stage & ': ' & $error.cause %}" } } }
    },
  ]

  query = {
    create        = true
    encryption    = "aws_key"
    max_scan_gb   = 50
    force_destroy = false

    access = {
      table_buckets = { orders = { arn = module.tables.arn, namespaces = ["silver", "gold"], kms_key_arn = module.kms.arn } }
    }

    saved_queries = {
      "build sales" = {
        database    = "gold"
        description = "Sums up the sales of each day. The pipeline runs it"
        query       = "INSERT INTO sales SELECT day, sum(total) AS total FROM \"s3tablescatalog/shop-prod-orders\".silver.orders WHERE day = current_date GROUP BY day"
      }
      "last week" = {
        database = "gold"
        query    = "SELECT * FROM sales WHERE day > current_date - interval '7' day ORDER BY day"
      }
    }
  }

  managed_policy_arns      = []
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  execution_logs           = { create = true, level = "ERROR", include_data = false, retention_in_days = 3 }
  tracing_enabled          = false

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["throttled"]
    thresholds    = { slow = 14400 }
  }

  alerts = {
    team = { sns_topic_arn = module.topic.arn, events = ["aborted", "timed_out"], enabled = true }
  }
}

module "analyst" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "analyst"

  trusted_principals = {
    account = { account_ids = [local.account_id] }
  }

  inline_policies = {
    query = { json = module.orders.query_user_policy_json }
    start = { json = module.orders.start_policy_json }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the pipeline, and its history is lost. | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. A change replaces the pipeline, and its history is lost. | `string` | `**Required**` | Yes |
| `name` | Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the pipeline, and its history is lost. | `string` | `**Required**` | Yes |
| `tags` | Additional tags of all resources. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `stages` | The pipeline: stages run one after the other, and the steps of one stage run at the same time. run_on is success (default) or failure: failure stages come last, and run only when a stage before failed. Each step, by label, has exactly one block: lambda, glue_job, glue_crawler, athena, redshift, batch, ecs, pipeline, http, sns, sqs, event, approval, wait or aws_api. Every step also takes when, for_each, output, retries (0), retry_wait_seconds (30), timeout_minutes (120, approval and pipeline 1440) and on_failure: stop (default) or continue. Text between {% and %} is an expression over $input and $results. See the README for the fields of each block. | `list(object({...}))` | `**Required**` | Yes |
| `triggers` | What starts the pipeline, by label. Exactly one of schedule (expression, timezone UTC, flexible_window_minutes), s3 (a new file: bucket, prefix, suffix), event (pattern as JSON), pipeline (another one ended: arn, statuses SUCCEEDED), queue (an SQS queue: arn, batch_size 1, filters, kms_key) and stream (DynamoDB or Kinesis: arn, batch_size 100, starting_position LATEST, filters, kms_key). input is the $input of the run, as JSON; without it a schedule gives { trigger = <label> } and the others the event. enabled = false pauses it. Empty (default): only by hand or by an app with start_policy_json. | `map(object({...}))` | `{}` | No |
| `overlap` | What a new run does while an older one still works: wait (default) looks once a minute and starts when all older runs ended, skip ends at once without doing anything, allow runs at the same time. With skip, the file or event of the new run is not worked on. | `string` | `"wait"` | No |
| `timeout_minutes` | Longest time of one run, with waiting for older runs and approvals. AWS then stops it as timed out. 1440 (default) is one day. | `number` | `1440` | No |
| `workgroups` | Athena workgroups that exist, for athena steps, by label: name, and policy_json with the rights that the pipeline needs there, such as writer_policy_json of analytics/athena. | `map(object({...}))` | `{}` | No |
| `query` | Everything to query the results with SQL, off by default: create = true makes an Athena workgroup with analytics/athena. It has max_scan_gb for each query (100), saved_queries by name, access (databases, table_buckets, buckets, lake_formation) and results, all as in that module. athena steps without workgroup run there. encryption of the results is that of the pipeline; set aws_key when athena steps write to S3 Tables, because AWS refuses that with your own key. force_destroy = true deletes the workgroup also with queries in it. | `object({...})` | `{}` | No |
| `encryption` | Encryption of the definition, the runs with their data, the logs, and the input of schedules and streams: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. AWS always encrypts, so there is no off. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. It is not for the data: jobs and tables have their own keys. | `string` | `null` | With `customer_key` |
| `kms_key_arns` | KMS keys of the encrypted topics and queues that steps send to. The role may then use them. | `list(string)` | `[]` | No |
| `role` | Your own role for the workflow in place of the one that the module makes: { arn }. It must trust states.amazonaws.com and have all rights for the steps. The triggers keep their own roles. | `object({ arn = string })` | `null` | No |
| `managed_policy_arns` | ARNs of more policies for the role of the workflow. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | ARN of a policy that limits what the roles of the module, for the workflow and the triggers, can ever do. null sets none. | `string` | `null` | No |
| `execution_logs` | Logs of each step to CloudWatch Logs, off by default: set create = true. level is ALL (default), ERROR or FATAL. include_data = true also writes input and output, which can hold personal data. retention_in_days is 3. The console shows each run for 90 days also without them. | `object({...})` | `{}` | No |
| `tracing_enabled` | true sends traces of the runs to X-Ray, which costs money. Off by default. | `bool` | `false` | No |
| `alarms` | CloudWatch alarms, off by default. Keys for the runs: failed, timed_out and throttled (number in 5 minutes, 1 by default), and slow (seconds of the slowest 5 percent), which exists only with an entry in thresholds. Each trigger also gets alarms for starts that failed. disabled skips single keys. | `object({...})` | `{}` | No |
| `alerts` | Messages about single runs to an SNS topic, by your own label, off by default. events: failed, timed_out, aborted, started, succeeded, pending_redrive; the first three by default. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the pipeline, which is its ARN. | No |
| `arn` | ARN of the pipeline, for the pipeline trigger or a pipeline step of another call, and for apps that start it. | No |
| `role_arn` | ARN of the role of the workflow, for the policy of a key, topic or queue that names roles. | No |
| `start_policy_json` | IAM policy for an app, a person or a CI job that starts the pipeline and looks at the runs. Attach it with inline_policies of security/iam/role. | No |
| `approver_policy_json` | IAM policy for who answers approval steps. AWS cannot limit it to one pipeline: the secret token in the message is the limit. Attach it with inline_policies of security/iam/role. Null without approval steps. | No |
| `query_workgroup_name` | Name of the Athena workgroup of the query section, for dashboards and drivers. Null without it. | No |
| `query_user_policy_json` | IAM policy for people and apps that query the results in this workgroup. Attach it with inline_policies of security/iam/role. Null without the query section. | No |
| `alarm_arns` | Alarm key to alarm ARN of the runs, for a composite alarm. Empty when alarms are off. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| `States.QueryEvaluationError` | A value in an expression does not exist, or has the wrong type | Test it with `$exists(...)`. "Test state" in the console tries an expression |
| `States.DataLimitExceeded` | More than 256 KB in one step | Pass names of files, and set `payload` and `output` |
| The apply says that the definition is not valid | AWS checks it only there, when a value was not known at plan | The message names the state, `<stage>/<step>` |
| New files start nothing | The bucket sends no events | `notifications = { eventbridge = true }` in `storage/s3/standard` |
| `AccessDeniedException` in an `athena` step | The policy of the workgroup does not have the table, or Lake Formation decides | `query.access`, or a grant for `role_arn` |
| A run waits for hours | An older run hangs, maybe at an `approval` | Stop it in the console, or lower `timeout_minutes` |

[Quotas](https://docs.aws.amazon.com/step-functions/latest/dg/service-quotas.html): 25,000 events for one run (about 45 hours of waiting for an older run), 1 MB for the definition, 256 KB for each value.

### Sandbox test

`tests/sandbox` makes a key, a topic and two pipelines, and checks that AWS accepts them. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It starts no run. Start `pipeline-sbx-dev-test` by hand before the test ends, or copy its inputs into a stack, to see every simple block work.
- The key stays in "Pending deletion" for 7 days.

## AWS References

- Steps and how they wait: https://docs.aws.amazon.com/step-functions/latest/dg/connect-to-resource.html
- Expressions: https://docs.aws.amazon.com/step-functions/latest/dg/transforming-data.html
- Variables: https://docs.aws.amazon.com/step-functions/latest/dg/workflow-variables.html
- Errors and retries: https://docs.aws.amazon.com/step-functions/latest/dg/concepts-error-handling.html
- APIs outside AWS: https://docs.aws.amazon.com/step-functions/latest/dg/call-https-apis.html
- Files in S3 as events: https://docs.aws.amazon.com/AmazonS3/latest/userguide/EventBridge.html
