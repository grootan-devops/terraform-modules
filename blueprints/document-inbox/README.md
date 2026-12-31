# Document inbox blueprint

Companies send documents by mail, and you get their text. Each mail is stored, opened in a small computer of its own that can reach nothing,
and read page by page. **No program of yours that has rights opens a file that nobody checked.**

```mermaid
flowchart LR
  company((Company)) -->|mail| inbox
  subgraph mail[mail layer]
    inbox["integration/ses/receiving"] --> export["observability/cloudwatch/export"]
    export --> search["cloudwatch/log-group: some days"]
    dns["network/route53/zone: MX record"]
  end
  subgraph data[data layer]
    mails["storage/s3/standard: mails"] --> q1["integration/sqs: mails"]
    documents["storage/s3/standard: documents"] -->|new file in checked/| q2["integration/sqs: documents"]
    documents <--> files["storage/s3/files"]
    scratch["storage/s3/express: scratch"]
    q3["integration/sqs: pages"]
    logs["storage/s3/standard: logs"]
    releases["storage/s3/standard: releases"]
  end
  subgraph app[app layer]
    opener["compute/lambda: opener"] <-->|bytes over HTTPS| checker["compute/lambda-microvm: checker"]
    splitter["compute/lambda: splitter"]
    reader["compute/lambda: reader"]
  end
  inbox --> mails
  export -->|long time| logs
  releases -->|Dockerfile| checker
  q1 --> opener -->|clean files| documents
  q2 --> splitter -->|pictures of pages| scratch
  files -->|/mnt/checked| splitter
  splitter --> q3 --> reader
  scratch --> reader -->|/mnt/results| files
```

The network layer has a VPC without a way to the internet, security groups, a filter for DNS names, an endpoint for SQS and the topic for alarms.
Each layer has its own KMS key and its own state.

## Start

You need an AWS account with a hosted zone in Route 53. The blueprint [`account`](../account/README.md) makes the zone.

1. Make the project with [`new.py`](../new.py), and set the values that it lists. Three need care:
   - **`domain_name`**: all its mail comes here. Take one without mailboxes of people, such as `inbox.example.com`.
   - **`scratch_zone`**: the ID of a zone, such as `euw1-az1`, and not its name. Take one of your `zones` that
     [has S3 Express](../../modules/aws/storage/s3/express/README.md#the-zone). For another Region change it by hand.
   - **`mailboxes`** in `project.hcl`: the names before the `@`. Mail to every other address is refused.
2. `cd envs/dev/network && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account. With
   `alarm_email`, click the link in the mail.
3. `cd ../data && terragrunt apply`.
4. **Upload the checker before the app layer**, or its image cannot be built. It is a zip with a `Dockerfile`, for ARM. Its path is
   `checker_code` in `env.hcl`:

   ```bash
   aws s3 cp checker.zip s3://<name of releases_bucket>/checker/1.0.0.zip
   ```

5. `cd ../app && terragrunt apply`, and release the code of the three functions: see
   [`compute/lambda`](../../modules/aws/compute/lambda/README.md#who-releases-the-code).
6. Set `take_jobs = true` in `env.hcl` and apply `app` again. **Not earlier:** the starter fails every message, and all end in the
   dead-letter queue.
7. `cd ../mail && terragrunt apply`. Send a test mail to the server in the output `mail_server`, on port 25, and look for the result.
8. Set `receive_mail = true` and apply `mail` again. This makes the MX record: from then on real mail arrives.

A new checker is a new path in `checker_code`, and `terragrunt apply` in `app`. **Build it again every month or two:** AWS retires old base images,
and then it does not start any more.

## What your programs get and must do

| Program | Gets | Does |
| --- | --- | --- |
| `opener` | A message of S3 with the path of a mail. `CHECKER_RUN_PARAMETERS`, `DOCUMENTS_BUCKET` | Starts a checker, sends it the mail, stores what comes back below `checked/`, and ends the checker |
| `checker` | The bytes of one mail over HTTPS. No rights, no network | Takes the mail apart, checks each attachment, and answers with clean files, or says no |
| `splitter` | A message of S3 with the path of a checked file. `CHECKED_FOLDER`, `SCRATCH_BUCKET`, `PAGES_QUEUE_URL` | Opens the file as a normal file, stores a picture of each page in the scratch bucket, and sends one message for each page |
| `reader` | That message. `SCRATCH_BUCKET`, `RESULTS_FOLDER` | Reads the picture, and saves the text below `RESULTS_FOLDER` |

- **The opener must never open the mail itself.** It has rights, and the checker has none. It must also not trust the answer: check the size
  and the type of each file, and choose its name yourself.
- **One checker for each mail.** Start it with `run_microvm(**json.loads(CHECKER_RUN_PARAMETERS), maximumDurationInSeconds=...)`, below
  `longest_run_seconds`, and always end it with `terminate_microvm`. The [code](../../modules/aws/compute/lambda-microvm/README.md#how-your-app-uses-it) is in the module.
- **A new file can be in the queue before it is in `CHECKED_FOLDER`.** The queue waits 30 seconds. If the file is still missing, fail the message, and it
  comes again. In the message the path is `checked/<file>`, in the folder it is only `<file>`, and S3 writes special characters as in a URL.
- **A message can come twice.** The same file must give the same result. Return `batchItemFailures` for a message that must be tried again. After
  five times it is kept aside, and you get an alarm.
- **Only S3 writes to `checked/`, and only the file system writes to `results/`.** When both change the same file, one version is put aside.
  Do not make the folder `results/` in the bucket by hand: it would belong to root, and the reader could not write.
- Scratch files are gone after one day. They are in one zone and have no copy: the splitter can make them again.
- **The sender of a mail can be forged.** A mail that fails both SPF and DKIM is dropped, and no more. Check in the opener if you know the company.

A result is in the bucket about a minute after it was saved. Another app reads it with `reader_policy_json` of the output `documents_bucket`. The bucket
sends its events to EventBridge, so a rule on `results/` can start the next step.

**The functions `splitter` and `reader` reach only S3, SQS and their files.** To read with Amazon Textract or Bedrock, add the service to `endpoints` in
`stacks/network/main.tf`, and the right to `inline_policies` of the reader.

## Where the logs are

| Log | Some days in CloudWatch | Long in the logs bucket |
| --- | --- | --- |
| Each mail that was taken | `/aws/vendedlogs/ses/<name>/messages` | `inbox/messages/` |
| Each mail that was refused, and why | `/aws/vendedlogs/ses/<name>/policy` | `inbox/policy/` |
| What the rules did with a mail | `/aws/vendedlogs/ses/<name>/rules` | No |
| Functions, checker, network | `/aws/lambda/`, `/aws/lambda-microvms/`, `/aws/vpc/` | No |

The logs bucket is in the data layer, so it stays when you destroy the mail layer. Logs have mail addresses, which are personal data: set
`log_archive_days` to what your rules allow.

You also get a message when something in the network asks for a name outside of AWS. **Mostly this is a bad attachment that tries to call home.**

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl),
[prod](envs/prod/env.hcl). That is the number of zones, how many functions run at once, how long mails, logs and old versions stay,
alarms, traces, and `protect` (only dev can be destroyed).

**The same everywhere:** encryption with your keys, TLS for mail, private buckets, a network without internet, the checker without rights, and all logs.

## What costs money while nobody sends a mail

- **The mail server, the biggest part.** AWS takes a fixed price by the month for each environment, also while it gets no mail. In dev destroy the `mail` layer when
  you do not test: `cd envs/dev/mail && terragrunt destroy`.
- The endpoint for SQS, by the hour, in one zone.
- The keys, the two lists of the DNS filter, the image of the checker and the alarms.
- The stored files. **Scratch files cost much more for each GB** than the others, so they stay one day.

## High availability and speed

Every environment, also prod, starts small: nothing of this is on until somebody asks for it. All of it costs more.

| prod lacks by default | Turn it on |
| --- | --- |
| The endpoint for SQS in a second zone: when its zone fails, the functions cannot send messages | `network.endpoint_zones = 2` or 3 |
| Faster functions | A higher `memory_size` in `functions`, such as 2048 for `splitter` and `reader` |

## When it does not fit

| You have | Take |
| --- | --- |
| Files that arrive in a bucket or from an app | The blueprint [`worker`](../worker/README.md) |
| A document that takes longer than 15 minutes | [`compute/batch`](../../modules/aws/compute/batch/README.md) in place of the splitter |
| Mail that people must also read | `relays` of [`integration/ses/receiving`](../../modules/aws/integration/ses/receiving/README.md) |
| Logs that nobody may delete before their time | `object_lock` of [`storage/s3/standard`](../../modules/aws/storage/s3/standard/README.md#object-lock) for the logs bucket. It cannot be turned off again |

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers.
