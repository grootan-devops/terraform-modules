# Worker blueprint

Work in the background: a new file in a bucket, a message of another app or a schedule becomes a job, and a function does it. **It costs
almost nothing while there is no work.** A job that fails five times is kept aside, and you get an alarm.

```mermaid
flowchart LR
  files((Files)) --> incoming
  app((Other app)) -->|producer_policy_json| jobs
  subgraph data[data layer]
    incoming["storage/s3/standard: incoming"] -->|new file| jobs["integration/sqs: jobs"]
    jobs -.->|failed 5 times| dlq[its dead-letter queue]
    results["storage/s3/standard: results"]
    topic["integration/sns: alarms"]
  end
  subgraph run[app layer]
    schedules["integration/eventbridge/scheduler"] --> jobs
    jobs --> worker["compute/lambda"]
  end
  worker --> results
```

Each layer has its own KMS key and its own state.

## Start

You need an AWS account.

1. Make the project with [`new.py`](../new.py), and set the values that it lists. `longest_job_seconds` and the schedules are in
   `project.hcl`: they belong to the code, so they are the same everywhere.
2. `cd envs/dev/data && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account. With
   `alarm_email`, click the link in the mail.
3. `cd ../app && terragrunt apply`.
4. Release your code: see [`compute/lambda`](../../modules/aws/compute/lambda/README.md).
5. Set `take_jobs = true` in `env.hcl` and apply `app` again. **Not earlier:** the starter fails every job, and all end in the dead-letter
   queue.

## What the code gets

| What | Where |
| --- | --- |
| A new file | The message of S3: `Records[*].s3.bucket.name` and `Records[*].s3.object.key` |
| A schedule | `{ "job": "<label>" }`, such as `{ "job": "clean-up" }` |
| Where results go | `RESULTS_BUCKET` |

- **A job can come twice.** The same file must give the same result.
- Return `batchItemFailures` for a job that must be tried again.
- Another app adds jobs with `producer_policy_json` of the output `jobs_queue` in its `inline_policies`.

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl),
[prod](envs/prod/env.hcl). That is how many jobs run at once, days that files and logs stay, alarms, traces, and
whether schedules run. **The same everywhere:** encryption with your keys, private buckets, rights, retries, and logs.

AWS runs all of it in several zones at no extra price. The function is small in every environment: when a job takes too long or runs out of memory,
raise `memory_size` in `worker` of `env.hcl`, such as to 1024.

## When it does not fit

| You have | Take |
| --- | --- |
| A container of your own, jobs longer than 15 minutes, or much memory | [`compute/batch`](../../modules/aws/compute/batch/README.md). Its input `events` starts one job for each new file, `schedules` at a time. It costs nothing while idle, and AWS stops no job that runs, except with `spot` |
| Many short messages all day, in a container | [`compute/ecs`](../../modules/aws/compute/ecs/README.md) with `scaling.queue`. AWS may stop a copy while it works, after 2 minutes at most |
| Several steps with decisions and waiting | [`integration/step-functions`](../../modules/aws/integration/step-functions/README.md) between the queue and the functions |
| Work for tables and reports | The blueprint [`data-lake`](../data-lake/README.md) |

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers.
