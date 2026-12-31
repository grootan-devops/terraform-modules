# Integration modules

Messages, events, workflows, APIs and email between the parts of a system.

| Module | Service | What it does |
| --- | --- | --- |
| [`sqs`](sqs/README.md) | SQS | A queue with its dead-letter queue, or a dead-letter queue on its own. Decides who sends and receives |
| [`sns`](sns/README.md) | SNS | A topic that sends to queues, functions, Firehose, websites, email and phones. Also the topic for alarms |
| [`eventbridge/rules`](eventbridge/rules/README.md) | EventBridge | Rules that send events of AWS services, or of a classic bus, to functions, queues, workflows and more |
| [`eventbridge/event-bus`](eventbridge/event-bus/README.md) | EventBridge | The new bus for events of your own apps. It keeps events, and has subscribers in this and other accounts |
| [`eventbridge/scheduler`](eventbridge/scheduler/README.md) | EventBridge Scheduler | Starts functions, containers, workflows, messages or any AWS API call at a time |
| [`eventbridge/pipe`](eventbridge/pipe/README.md) | EventBridge Pipes | Moves events from one queue, stream or Kafka topic to one target, with filter and enrichment |
| [`step-functions`](step-functions/README.md) | Step Functions | A workflow of several steps, with a role that may use only what you name, versions, aliases, logs and alarms |
| [`api-gateway/http`](api-gateway/http/README.md) | API Gateway | One HTTP or WebSocket API: routes to functions, web addresses, your VPC or AWS services. Simple and cheaper |
| [`api-gateway/rest`](api-gateway/rest/README.md) | API Gateway | A REST API, public or private, with WAF, API keys and limits for customers, checks of requests, cache and canary |
| [`appsync/graphql`](appsync/graphql/README.md) | AppSync | A GraphQL API: your schema, sign-in, tables, functions and other data sources, and joining the APIs of several teams |
| [`appsync/events`](appsync/events/README.md) | AppSync | Live messages to many people over WebSocket, without a server and without GraphQL |
| [`ses/sending`](ses/sending/README.md) | SES | Lets a domain send email: DKIM, safe settings, the list of DNS records, events, other senders |
| [`ses/receiving`](ses/receiving/README.md) | SES Mail Manager | Receives email for a domain and stores, forwards or refuses it. **For mail from the internet it has a fixed monthly price** |

## Which one

| You need | Take |
| --- | --- |
| One app gives work to another | `sqs` |
| One message for several receivers | `sns`, or `eventbridge/event-bus` when each wants other events |
| To react to something in AWS, such as a new image | `eventbridge/rules` |
| Something at a time of day | `eventbridge/scheduler` |
| A queue or stream to one target, without code | `eventbridge/pipe` |
| Several steps with waiting, retries and decisions | `step-functions` |
| An API | `api-gateway/http`. For a private one, or with WAF and API keys, `api-gateway/rest` |
| An app that asks for exactly the data it needs | `appsync/graphql` |
| Live messages to browsers and phones | `appsync/events` |
| Mail | `ses/sending`, `ses/receiving` |

## How they fit together

```mermaid
flowchart LR
  user((User)) --> api[api-gateway, appsync] --> fn[compute/lambda]
  fn --> bus[eventbridge/event-bus]
  bus --> sqs --> worker[compute/lambda, compute/ecs]
  bus --> steps[step-functions]
  sqs -.->|failed messages| dlq[its dead-letter queue]
  aws[Services of AWS] --> rules[eventbridge/rules] --> sns --> people((People))
  scheduler[eventbridge/scheduler] --> steps
```

**Order:** key, queue, topic or bus, then who sends and who receives.

**The two directions of a right:** a role gets `producer_policy_json`, `publisher_policy_json` or `consumer_policy_json`. A service of AWS,
such as S3 or EventBridge, is named in `producers` or `publishers`.

**An encrypted queue or topic needs both keys to agree:** the key must allow the service that sends. Each README says which one.

## The same in every environment

Messages, filters, retries and rights. What differs: alarms, how long logs stay, and which schedules run in dev.
