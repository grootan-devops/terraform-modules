# TODO

Only open work. What is built is in the README of each module, in the table "Baseline features".

## Needs a sandbox run first

- [ ] Each blueprint once in a sandbox account, as in [tests/blueprints/SANDBOX.md](tests/blueprints/SANDBOX.md). Start with `serverless-api`, then `worker`, `web-app`, `account`, `data-lake`, `ai-agent`, `mobile-app`, `databases`, `document-inbox`, `central-firewall`, and last `online-shop` and `many-accounts`
- [ ] Run the sandbox test of every module once in a test account, before the first release. None has run in AWS yet
- [ ] `security/kms`: does AWS take `*` alone as an action, and an ARN as the resource, in a key policy? `aws_services` allows both, and the AWS docs name neither
- [ ] EventBridge and an encrypted queue: AWS shows no condition for the key. The examples use `aws:PrincipalIsAWSService`. Look if a message arrives, in `integration/sqs`, `integration/eventbridge/*` and `compute/batch`
- [ ] `network/cloudfront`: take away `rollout`, a cache policy, a key group and gRPC, and look that a second plan is empty. `network/load-balancer`: take away mutual TLS and the trust store
- [ ] `ai/agentcore/agent`: a harness may write a log policy for the whole account, as the harness guide of AWS shows it. The guide for traces says that its own log group is enough. Try it with
  only that log group and look if the stream `spans` fills, then take `*` away in `iam.tf`
- [ ] `storage/backup`: the daily report arrives in the bucket, and a copy reaches the air-gapped vault
- [ ] `security/guardduty`: does the scan of a bucket go on after an apply of `storage/s3/standard` with `notifications`?
- [ ] `database/rds/instance`: a Db2 `database_name` with more than 8 letters. Two AWS pages say 8, one says 64
- [ ] `network/arc`: `rds_create_replica` for a database with your own key
- [ ] `website-monitoring`: AWS creates the log group of a canary with a random name, without our key and end date. Set 3 days by hand after
  the first apply, see its README. A new canary with alarms: no message in the first 15 minutes, and one when the site is really down
- [ ] `network-monitoring`: confirm that Internet Monitor uses the log groups that the module creates first
- [ ] `resilience-hub`: confirm the parameters of `aws:memorydb:multi-region-cluster-pause-replication` (AWS writes `region` in one place and not
  in the other), then add it to `REGION_DISCONNECT`
- [ ] `network/ipam`: is `SubnetIPUsage` 0 to 1 or 0 to 100? The default threshold is 0.8. If it is 0 to 100, the alarm rings at once
- [ ] `network/vpn`: check that `tunnel1` of the secret is Tunnel 1 in AWS, and that a new key for one tunnel leaves the other alone. Try Cloud
  WAN and the concentrator, which CloudFormation allows but describes only in its schema
- [ ] `storage/s3/standard`: try the logs of Global Accelerator, `min_tls_version = "1.3"` with log services, and a copy to another account. Turn on a VPC flow log into the bucket with the same role, and plan the bucket again: does AWS overwrite its policy, only add to it, or leave it alone? Then correct the README
- [ ] `storage/s3/table`: try a copy to another Region in two applies, and `force_destroy` with copied tables
- [ ] `account-settings/s3`: try the Lake Formation role. Import a catalog that the console made, and look that the next plan changes only tags. Change `encryption` while a dashboard has `export.table = true`
- [ ] `security/secrets-manager`: which field names the secret in `ReplicationFailed`? Then remove `exists = false` from the pattern. Look if AWS takes a rotation on an empty secret, and `*` with `aws:PrincipalOrgID`. Does a role with only `kms:DescribeKey` on the key make a secret without a value?
- [ ] `integration/ses/sending`: in the SES sandbox AWS may also check a right on the receiver. Look if `sender_policy_json` is enough there
- [ ] `cross-account-observability`: send logs from an account that is allowed only through `organization_ids`. AWS documents the trust of the role with account IDs, and
  the module uses `aws:SourceOrgID` for organizations. Also try `central_logs` with a key of yours and the tag `LogsManaged`. The role in the sending account needs `logs:PutLogEvents` on its own log group. Does a `DATA_PROTECTION_POLICY` in the central account mask the lines that
  `central_logs` copies, and which retention do these copies get? Take a filter out of a link without `*`, and look if AWS keeps it
- [ ] `network/vpc-endpoint`: try `opensearch_endpoints` and `redshift_endpoints` from a second account, and `network/load-balancer` with a Global Accelerator there
- [ ] `network/waf`: try `upload_paths` behind a load balancer with a file of 5 MB and with JSON of 9 KB, on an upload path and on another one
- [ ] `security/cognito`: try the secret of Google in the stack, MFA by email without a phone number as the second way to recover, a second plan
  with SAML, and look if alerts and alarms get data
- [ ] `security/security-lake`: look if AWS returns the key ARN as it was given (else each plan shows a change), and
  if a copy works without the metastore role as administrator in Lake Formation. Does `retention.delete_after_days = 0` on a data lake that exists end the deletion of logs, and `copy_to_main_region` back to `false` the copy? Encrypt the queues
  `AmazonSecurityLakeManager-*` with the key of the data lake, and look that new files still get into the tables. Does AWS take `move_after_days = { GLACIER_IR = 30, DEEP_ARCHIVE = 90 }`?
- [ ] `integration/sns`: look if messages arrive with `aws:SourceAccount` in the key policy, if logs of a FIFO topic arrive, and if a second
  plan with `https_delivery` shows no change
- [ ] `integration/sqs`: try `redrive_sources` with a queue that does not exist yet, and the change from `aws_key` to your own key
- [ ] `integration/eventbridge/rules`: look if the bus loses its old key after a change to `aws_key`, if the replication role works, and which form of
  `input` Run Command takes
- [ ] `integration/eventbridge/event-bus`: several subscribers in one apply, `kms:Decrypt` for publishers, the statement for encrypted subscriber logs, and if the call of ECS takes field names with a capital letter
- [ ] `integration/eventbridge/scheduler`: does the dead-letter queue work without `scheduler.amazonaws.com` in its key policy?
- [ ] `integration/eventbridge/pipe`: a second plan while the log is `OFF`, the rights for each target, and the log group of Kafka and MQ sources
- [ ] `integration/step-functions`: the source ARN for distributed Maps, and logs that are turned on right after the role changed
- [ ] `integration/api-gateway/http`: look if a removed WebSocket route really stops, and try VPC link, own domain, mutual TLS and another account.
  Also look what AWS does with a stage limit above the limit of the account, and if the list of Regions with a smaller limit is still right
- [ ] `integration/api-gateway/rest`: a route with an authorizer and an API key, `throttling` of paths with several parts, `$default` as content type, a
  canary, and a second plan with a private domain
- [ ] `integration/appsync/graphql` and `events`: look if logs arrive, and if a merged API answers with the role of the module
- [ ] `database/dynamodb`: look if the alert `policy_changed` arrives, if the index and Kinesis alarms get data, and if a restored table is
  complete after the second apply. Look if the plan stops when the last global index is removed. Try strong consistency with a witness, and the change between on-demand and provisioned
- [ ] `database/keyspaces`: look if AWS returns the types `set` and `tuple` as they were sent, then allow `tuple`. Also the CLI commands in
  the messages (new column, capacity mode), and a reader without `kms:Decrypt`
- [ ] `database/dax`: read a table through the cluster with a client, and look if two subnet groups can share a subnet
- [ ] `database/rds/instance`: look if a second plan is empty, at the second apply after a restore, and turn the audit log on and off. By hand:
  `replica_of` and its promotion, blue/green, a feed to Redshift with your own key, and the move from 3.1.0
- [ ] `database/rds/instance`: try MariaDB, Oracle, SQL Server and Db2 once by hand, Oracle first. SQL Server also as Developer Edition with an own engine version
- [ ] `database/rds/aurora`: log in with IAM, a switchover and an empty plan after it, a major upgrade, turning reader scaling off, and a feed to a real Redshift. Limitless has its
  own sandbox test: look at the login with IAM and at the alarms
- [ ] `database/rds/proxy`: which value has `TargetRole` for the writer? Then use it for `connections` and `pinned`, which now add writer and
  readers. Look if the CLI can empty the pinning filter
- [ ] `database/dsql`: look if alerts arrive, above all `policy_changed`, if the alarm `connections` gets data, and change a setting while the cluster is idle
- [ ] `database/elasticache`: look if a second plan is empty with users, for both types, and try the move from 3.1.0
- [ ] `database/memorydb`: log in with IAM, and look how a destroy ends with a final
  snapshot and with two Regions
- [ ] `database/neptune`: a joined Region with `aws_key`, the parameter group of readers made by auto scaling, and an empty plan after a planned failover. Also make a
  graph with the commands of the README, and try its endpoint, policies and alarms
- [ ] `database/documentdb`: a second plan that shows no change, a joined Region with `aws_key` and its destroy, a new `password_version`, a clone, IAM login in 8.0
- [ ] `compute/ec2`: a second plan that shows no change, a new image with data disks and termination protection, start and stop by schedule with an own key, a group with an own key, hooks on the first servers, and a rolling update that goes back. A reservation inside a cluster placement group, a changed hook on a running group, and if the alarm `surplus_credits` fires: AWS charges at the end of the hour, and the alarm wants 3 values in a row
- [ ] `compute/eks`: a second plan that shows no change, all add-ons with their own role, a mount of S3 and EFS, the disk driver with an own key, the autoscaler, an upgrade by one version, `newest_image`, and a capability. Windows nodes with `enableWindowsIpam` as text in `addons.vpc_cni.configuration`, a warm pool with `HIBERNATED` (the template has no hibernation setting), and encrypted disks after the grant rule of the disk driver
- [ ] `compute/lambda`: a second plan that shows no change, a release by the deployer role, each event source, `capacity_provider` with an own key and without an alias, S3 Files, and durable runs with an own key
- [ ] `compute/ecs`: a volume with `s3_files` on Fargate, with a mount that reads and one that writes
- [ ] `analytics/glue`: `linked_databases` to a second account and a second Region, read by a job and by Athena
- [ ] `compute/lambda`: `provisioned_scaling` by load and by schedule, a second plan after AWS changed the number, and a higher `provisioned_concurrency` with only schedules
- [ ] `compute/lambda`: `release` with the deployer role: canary, linear, a test function, an alarm that takes the old version back, and a release together with `provisioned_concurrency`
- [ ] Scaling with `schedules` in `database/{rds/aurora,neptune,elasticache,dynamodb,keyspaces}`: a schedule that runs, and a second plan after it that shows no change
- [ ] `compute/ecs`: an app on Fargate with an own key, a second plan after a canary and linear release, a queue that starts the first copy from 0, a schedule that runs, taking away the last hook or Service Connect, moving an app between Fargate and servers, `terraform state mv` for `managed_by`, and for managed servers the key of their disks. Take away an EBS volume, which the provider does not send, and look if AWS wants a namespace for `service_connect`
- [ ] `account-settings/ecs`: a destroy with `fargate_update_windows`, and `ipv6_addresses`
- [ ] `compute/batch`: servers with a key of yours, access to an EKS cluster, and the account condition in the trust of the execution role
- [ ] `compute/lambda-web`, `compute/lambda-microvm`: `lambda:PassNetworkConnector` limited to one connector. The guide says that it works, the service reference names no resource
- [ ] `integration/ses/sending`: look if the DKIM records come back in the first apply
- [ ] `integration/ses/receiving`: store a mail in the archive with your own key and find it again, change the key, and try a relay without login
- [ ] `management/appconfig`: look if a rollback works after the old version was deleted
- [ ] `security/ssm/parameter-store`: the placeholder of a webhook, and a second plan that shows no change
- [ ] `security/ssm/patching` and `node-management`: one real server, with output in a bucket with your own key. Does State Manager take `* *` for both days in cron, and `alerts` with about 40 associations (an event pattern has at most 2,048 characters)?
- [ ] `account-settings/ssm`: a second plan that shows no change, and a session with key and log
- [ ] `account-settings/sns`: send one SMS, look for its log entry, and turn the sender and the logs on and off
- [ ] `network/route53/zone`: look if Route 53 accepts the policy on the log group itself, if a second plan with `exclusive_records` and a long TXT value is
  empty, and try a VPC of another account and a routing control
- [ ] `network/route53/resolver`: look if AWS adds the log policy for `/aws/vendedlogs/` by itself, and try a shared rule and log in another account
- [ ] `network/arc`: run a plan once, with its rights for each kind of step. Look how fast the health checks appear, how zone events name a resource (then filter them), if
  `threshold` 0 is right for `AND` and `OR` rules, and try a cluster for one hour
- [ ] `storage/backup`: look if the tag selection finds a new resource, if the alarm of a copy to another **Region** gets data in the Region of the source, and if a backup really goes at its end
  while `stop_manual_deletion` is on. Try the air-gapped vault and a copy to another account
- [ ] `account-settings/resilience`: stop the failure tests and allow them again
- [ ] `account-settings/backup`: a second plan that shows no change, in a Region with every service and in one that lacks a service. Look if AWS returns only `DynamoDB` and `EFS` for full management
- [ ] `security/config`: turn on all services once in a test account. Look which rules AWS refuses without a value, and if the apply of several hundred rules is too fast for AWS. A second plan with a repair that has several parameters. Does the own account in `aggregator.account_ids` need `allow_aggregation_by` for itself?
- [ ] `security/cloudtrail`: an organization trail, also from the delegated administrator with `logs`, network events, and a sign-in as root that reaches the topic from another Region
- [ ] `security/guardduty`: the extras that AWS turns on by itself, a scan of a file with a test virus, and `ai_protection` in a Region that has it
- [ ] `security/macie`: a job with `sample_percent = 1`. Expect that automated discovery is on after the first apply: the price page of AWS says so, the guide says "depending on your account settings" and not which. Look with
  `aws macie2 get-automated-discovery-configuration`
- [ ] `account-settings/data-catalog`: the encryption role with a table that a user without key rights opens, if Glue sends `aws:SourceAccount` for it, a second plan with `aws_key` that shows no change, a change of `default_access` both ways, `cross_account_version = 5` and then a destroy, a role of another account through `catalog_access`, and the alerts. A job of `analytics/glue` with `access.lake_formation` and `full_table_access_engines = true`
- [ ] `analytics/pipeline`: a run of every block, two runs at the same time with `wait` and `skip` (the format of `StartDate` in `ListExecutions`), a failure stage, `for_each` with `continue`, an approval by mail, an `athena` step that writes to S3 Tables, a crawler that already works, each trigger, and the names of the errors that are repeated by themselves
- [ ] `analytics/glue`: a job that reads bronze and writes silver in S3 Tables and is refused for gold, `lake_formation`, bookmarks, a JDBC connection with a secret ARN and a network, a Kinesis stream, the two log groups of a job, a crawler, `optimize`, each alert, and a second plan that shows no change after a job wrote to an Iceberg table. A connection of a type under "Others" (AWS may want a login with BASIC or CUSTOM), the keys of the secret for BIGQUERY and OPENSEARCH, the options of SAPHANA, TERADATA and VERTICA, the worker that AWS takes with `glue_version = "6.0"` and no `worker_type`, a change from 6.x back to 5.1, and a second plan of a crawler with `catalog`
- [ ] `analytics/redshift`: both types, a login and a query by a role with `client_policy_json`, `COPY` with `data_access`, S3 Tables, zero-ETL from DynamoDB and Aurora, `price_performance` on and off again, a message of `alerts` with `aws:SourceAccount` in the topic policy and in the key policy, `backup_copy` with a key, a paused cluster, and a second plan that shows no change. New files of a bucket: the AWS example has the resource `<bucket ARN>:*` in the bucket policy, ours has the bucket ARN
- [ ] `analytics/opensearch/serverless`: a second plan that shows no change, also with `aws_key`, a request through a VPC endpoint `aoss-data`, a knowledge base of Bedrock and Firehose with a NextGen collection, a role that does not exist yet in `writer_arns`, and the alarms of the group
- [ ] `analytics/opensearch/ingestion`: each source and sink, a private NextGen collection with the network policy that AWS makes, a second plan that shows no change, Kafka without `AlterCluster`, the names of the metrics, and if the trust can name the account
- [ ] `analytics/opensearch/domain`: the policy of the log groups, which AWS checks when logs are turned on, a second plan that shows no change, a lower `engine_version`, which must fail and keep the domain, each login, `standby` with warm and cold nodes, a dictionary, `vpc_endpoints`, a connection to another account, and `ai` on and off. Does the metric `Nodes` count coordinator nodes? If yes, count them in `node_count` of `locals.tf` too: today `node_missing` rings late with `coordinator_nodes`. Does AWS check the memory of `coordinator_nodes` also for a new domain?
  A query over `connections` with only `reader_policy_json`, and one from another account. A login with `saml` at `dashboard_url` of a `dualstack` domain without `custom_domain`. The way back from `or2` to `r7g`, the own account in `vpc_endpoint_accounts`, and version 3.8, on which two AWS pages disagree
- [ ] `analytics/firehose`: records into S3 Tables with the role limited to one namespace, in IAM mode and with Lake Formation, `route` with a fixed name and with a field, a Glue table in a normal bucket, `partition_by` with `split_json`, `add_newline`, a function, `vpc` with rights on single subnets and security groups, Kafka, Redshift Serverless with a secret, each alarm, if the trust can name the account, and a second plan that shows no change
- [ ] `analytics/kinesis`: a second plan that shows no change, also with `warm_mib_per_second` in an account with On-demand Advantage and after it is removed, more than 5 consumers in one apply, a writer and a reader of another account with your key, and a change of key while records are read
- [ ] `analytics/lake-formation`: a second plan that shows no change for each kind of grant (all six rights on a table may come back as `ALL`), a query by a role with `without_columns` and with `rows`, a grant and a tag on S3 Tables, `opt_in` in a hybrid location, a group of IAM Identity Center, another account, and if a removed grant is really gone
- [ ] `analytics/athena`: a query by a role with `user_policy_json` on a Glue table and on S3 Tables, with IAM and with Lake Formation, a write to S3 Tables with `writer_policy_json` and managed results with your own key, if `SUM(ProcessedBytes)` counts each query once, the spelling of the state `CANCELLED` in events, `capacity` and its removal, `identity_center`, and a second plan that shows no change
- [ ] `storage/s3/multi-region-access-point`: a failover and back, a request with SigV4A by a role with `writer_policy_json` (its condition `s3:DataAccessPointArn` on the buckets), a role of another account, `only_from_vpc_ids` with a VPC endpoint, a changed bucket list with the same name, which must fail and keep the old one, and a second plan that shows no change
- [ ] `network/route53/profile`: a zone, a rule, an interface endpoint with and without private DNS, query logs and a new firewall priority, a VPC of another account through `security/ram`, and a second plan that shows no change
- [ ] `storage/s3/standard` with `access_grants`: a read and a write through `s3:GetDataAccess` by a role and by a group of the directory, a role that asks for another folder and is refused, another account, and a destroy of the bucket before the instance
- [ ] `storage/s3/express`: a session that reads and one that writes, a role of another account, an access point with `prefixes` and `permissions`, the clean-up by `lifecycle.s3.amazonaws.com`, a list with a key, `encryption` from `customer_key` to `aws_key`, and a second plan that shows no change. Does the clean-up delete a file in a bucket with your own key?
- [ ] `storage/s3/files`: the role with only the rights below `prefix` (the status must be `AVAILABLE`), a rule for a folder below `prefix`, a mount through an access point and one that is refused, a change in both directions, `allow_outside_vpc`, and a destroy right after a change. An access point with the path `/`, and if the events of the bucket still arrive after an apply of `storage/s3/standard` with `notifications`
- [ ] `storage/efs`: a copy in another Region, its alarm `replica_late`, and a mount without TLS, which must fail. An access point with the path `/`
- [ ] `network/cloudfront`: each kind of origin, a function URL, `multi_tenant` with a certificate of AWS, `rollout`, and a second plan that shows no change
- [ ] `network/load-balancer`: one of each `type`, a target group first and its load balancer later, and mutual TLS
- [ ] `network/waf`: change a managed rule set twice and look if the web ACL shows no change, and try the paid sets for one hour
- [ ] `compute/ecr` and `account-settings/ecr`: an image through the cache, a copy in another account, and the alerts
- [ ] `security/acm`: a certificate by email, and the alerts
- [ ] `security/acm`: ACME with a real client such as certbot, and if a new role works in the first apply
- [ ] `security/guardduty`: `trusted_entity_lists` and `threat_entity_lists` with a domain name, and a bucket of another account
- [ ] `security/inspector`: one CIS scan. In which week does a monthly one run, and how do several tag keys count together?
- [ ] `account-settings/bedrock`: a second plan that shows no change, a call with a text above 100 KB and an image, and an agent that reads a login with the vault on your
  key. By hand: terms of a model that is subscribed already, and a second enforced guardrail next to one from the console
- [ ] `account-settings/cloudwatch`: turn `transaction_search` on and off, and look for a trace in `aws/spans`
- [ ] `ai/bedrock`: a second plan that shows no change (the order of the lists), the change to `aws_key`, and a call from another account with a key of yours. Needs an organization. A guardrail with `STANDARD` in GovCloud (US-East): one AWS page has it, another one not
- [ ] `ai/knowledge-base`: one sync and one search with each type, a second plan with a connector, and a search from another account. A sync of pictures with Nova Multimodal Embeddings, `access_lists` for S3 without `access_list_key`, and Zendesk with `access_lists`: AWS pages disagree on both
- [ ] `ai/agentcore/gateway`: one call for each kind of target and login, new policies while `ENFORCE` is on, removing a target that a policy names, the alarms, a rate limit, and a
  caller in another account
- [ ] `ai/agentcore/agent`: does the Cloud Control API make a harness, and does a second plan run without the message that AWS has other settings? A failed update, removing `container`, two agents with one memory, and limits by `actor_ids`
- [ ] `ai/agentcore/agent`: a second plan that shows no change with all parts, a harness with a memory and gateway of another account, a caller in another account, removing the last tool,
  turning memory on later, online evaluation of a new agent, and if the alarms get data
- [ ] `compute/ecr`: does AWS take an Azure address with `-`, and a pull from another account with your own key without a right on the key?
- [ ] `storage/backup`: `legal_holds`: a hold without any backup, a hold on ARNs, and a change of a hold
- [ ] `database/keyspaces`: `types`, and in which form AWS returns a `frozen<...>` column
- [ ] `analytics/glue`: `zero_etl` from DynamoDB into S3 Tables with your key, and the format of the interval
- [ ] `database/rds/instance` and `database/rds/aurora`: the steps for a blue/green update in the README, once with test data
- [ ] `analytics/opensearch/serverless`: `indexes` with a vector field in a private collection, and a knowledge base on it. The AWS docs show only text fields for this type. The role that runs the test goes into `sandbox_principal_arn`
- [ ] `observability/cloudwatch/alarm`: `log_alarms`, also inside a composite alarm. `observability/cloudwatch/log-group`: `scheduled_queries`, and if their time zone counts
- [ ] `storage/s3/vector`: turn on full-text search by hand, on an index with and one without `non_filterable_metadata_keys`, and read the plan. By the code of the provider the second index is replaced
- [ ] Logs by `aws_cloudwatch_log_delivery` (`observability/cloudwatch/export`, `ai/knowledge-base`, `network/cloudfront`, `storage/s3/standard`, `integration/eventbridge/rules`, `integration/ses/receiving`): replace the source, and look that its delivery is replaced too, without an error
- [ ] `compute/lambda`: a failed asynchronous call of a function with `durable` arrives in the dead-letter queue, also through the alias, and Lambda writes to the log group of the servers that the module made
- [ ] `ai/agentcore/agent`: turn `jwt` on for a runtime and a harness without `replace_triggered_by`. AWS documents that the login can change in place. If the ID stays, make a new agent only when `jwt` is taken away from a harness: the provider cannot do that in place
- [ ] `ai/agentcore/agent` and `gateway`: an AWS workshop saw each metric under four sets of dimensions, and `Resource` alone was none of them. Look which sets there are, and ask for one with `FROM SCHEMA(...)`, so that no request counts more than once
- [ ] `ai/agentcore/gateway`, with your own key: a new gateway, a changed target, a call of a tool and a decision in `ENFORCE` worked on 2026-12-30 with `UseKey`, `UseKeyForTargets` and `UsePolicyKey`. Look in CloudTrail if `kms:DescribeKey` and `kms:CreateGrant` ever come from the role of the gateway, and take `DescribeKey` and `GrantKey` away if not
- [ ] `ai/agentcore/gateway`: are 30 seconds enough for new rights of the role in `time_sleep.role_rights`? And how many policies can AWS create at a time without `An internal error occurred during creation`?
- [ ] `ai/agentcore/gateway`: one call of a `smithy` target (EventBridge Scheduler), once with `Endpoint`, and a token exchange with `actor_token = "AWS_IAM_ID_TOKEN_JWT"`
- [ ] `ai/agentcore/agent`: does a runtime take an image of `public.ecr.aws`? The API pattern allows it, the module does not. And a `memory.model` that runs only on the endpoint `bedrock-mantle`: the role that AWS shows for memory now also has `bedrock-mantle:CreateInference`
- [ ] `resilience-hub`: take `policy` out of a service and look if AWS takes it away. The provider sends nothing for it. If AWS keeps it, the row in "What can fail" is right and can lose "Not confirmed"
- [ ] `resilience-hub`: look in the target preview of a `REGION_DISCONNECT` if the filter `ServiceRegion` finds an endpoint to another Region, and none of the own Region
- [ ] `management/license-manager`: try `minimumCores` and `maximumSockets` with `counting_type = "Instance"`. The user guide of AWS allows them, the description of the API does not. If AWS takes them, add them to `rule_names` in `locals.tf` and to the README
- [ ] `security/ram`: must Region switch plans, billing views and dashboards be shared from `us-east-1`, like Cloud WAN and CloudFront? Then add them to the rule in `shares.tf`
- [ ] `analytics/opensearch/ingestion`: load one small file from S3 into OpenSearch and a bucket (`sink.s3`), and count the documents after 10 minutes. There must be one of each. Also look that a Kinesis stream without `fan_out` brings records
- [ ] `network/cloudfront`: does `static_ips` work with `ipv6 = true`? If AWS refuses it, add a rule. AWS must approve the list first, which takes up to two days. And does AWS refuse `client_certificates` with HTTP/3, or take it without effect?
- [ ] `network/waf`: after 2027-02-01 take the old prices out of the README. AWS names two limits for the units of a web ACL: 2,500 on the page with the prices, 5,000 on the page with the quotas. Look which one is right and correct the check
- [ ] `database/memorydb`: look that a second plan with `users` shows no change. The strings name `resetchannels`, because AWS returns it in an example
- [ ] `integration/ses/receiving`: does an archive that waits for its deletion keep its name for 30 days?
- [ ] `network/route53/zone`: a protected record that is changed on purpose, a name with `*`, and a health check of a private address with its alarm
- [ ] `compute/ec2`: `maintenance_times`. Does the schedule connect the window to the tag, what does AWS answer the next day, and does a destroy remove a connected window?
- [ ] `account-settings/ecr`: `signing`: push an image and verify its signature. AWS names 10 rules in the guide and 50 in the schema
- [ ] `integration/ses/receiving`: `address_lists`: import addresses, and a mail from one that is blocked
- [ ] `network/route53/zone`: does Route 53 send `aws:SourceAccount` for `kms:CreateGrant`? AWS shows that statement without it, the example and the test have it
- [ ] `analytics/kinesis`: does AWS refuse `shards = 4` for an on-demand stream that has 4 shards already? The provider asks for the number in every change to `provisioned`
- [ ] `database/rds/proxy`: the helper `tests/sandbox/instance` names no engine version. RDS Proxy does not take SQL Server 2025: set a version when it becomes the default

## Wait for the Terraform provider

Check again after an upgrade. Not possible in 6.75.0:

- [ ] `resilience-hub`: reports in S3. Without them old assessments are lost when a service is replaced
- [ ] `analytics/opensearch/domain`: `AcceptedWarnings`, and more than 150 warm nodes
- [ ] `cross-account-observability`: `CentralizeWithDataProtection` in the source of `central_logs`. Without it AWS copies masked data unmasked. Then set it to `ENABLED` by default, and take the warning out of the README
- [ ] `website-monitoring`: take a canary out of its VPC (issue 33547, closed without a change)
- [ ] `security/config`: a repair for rules with 65 to 128 characters. AWS allows 128, the provider 64
- [ ] `network/client-vpn`: certificate revocation lists, and accepting an endpoint on a transit gateway of another account
- [ ] `account-settings/ec2`: force IMDSv2 for all instances, not only as the default
- [ ] `storage/s3/table`: metrics and alarm of a failed copy, access logs, storage class
- [ ] `security/secrets-manager`: a copy of a secret in another account
- [ ] `security/security-lake`: the administrator account, sources for new accounts, and messages about failures
- [ ] `storage/s3/vector`: access logs, and full-text search
- [ ] `security/cognito`: your own KMS key for the users, a copy in another Region, passkeys with required MFA, SMS through End User Messaging,
  and TLS 1.3 only on your own domain
- [ ] `integration/eventbridge/event-bus`: own resources for subscribers, event sources and the policy, in place of Cloud Control
- [ ] `integration/eventbridge/rules` and `integration/sns`: write-only arguments, so that connections and apps on phones are possible without a
  secret in the state
- [ ] `integration/eventbridge/scheduler`: the new event bus as a target. `integration/eventbridge/pipe`: 0 retries for a stream
- [ ] `integration/appsync`: a change of the event bus of a data source is not sent
- [ ] `database/dynamodb`: vector indexes, copies in another account, removing the last global index, protection and tags already at an import or restore, auto scaling of indexes without a change at each plan, and CSV headers in the right order
- [ ] `database/keyspaces`: CDC streams, warm throughput, `list<frozen<type>>`, adding a Region or column without the CLI, capacity for copied tables
- [ ] `database/dax`: the network type (IPv4, IPv6)
- [ ] `database/rds/instance`: a key for a restore, extended support after the creation, a safe blue/green update, a custom engine version for
  normal SQL Server, stopping and starting a database, and the parameter group of a Db2 replica in the same Region
- [ ] `database/rds/aurora`: extended support after a restore to a time, blue/green, and a restore of a Limitless cluster
- [ ] `database/rds/proxy`: the IP version of an additional endpoint, and removing `init_query` and the pinning filter (issue 49875)
- [ ] `database/dsql`: point-in-time recovery, which is off until then (pull request 51991 is open), a restore to a point in time, metric groups, and changing the key of a cluster in two Regions (issue 51257)
- [ ] `database/elasticache`: a last backup of a serverless cache, durability and the size of Memcached nodes in place
- [ ] `database/memorydb`: a new `node_type` over several Regions (pull request 48832), deleting two Regions in one run (issue 41623), and write-only passwords
- [ ] `database/neptune`: `aws_neptunegraph_graph` has no `compute_configuration` (issue 51456). When it has, make the graph in `analytics_graphs` when `id` is left out
- [ ] `database/neptune`: restore to a point in time, and the running version next to the wanted one
- [ ] `database/documentdb`: stop the plan when `serverless` is removed, because AWS then replaces the cluster. Today only the README and the input warn
- [ ] `network/route53/zone`: routing by zone (AZ affinity)
- [ ] `network/route53/resolver`: `DELEGATE` rules, the server name of a DoH target, DNS64
- [ ] `network/arc`: the step for Systems Manager Run Command
- [ ] `security/macie`: automated discovery, and lists of allowed texts: AWS has them, but neither the provider nor CloudFormation can use one in a job
- [ ] `account-settings/data-catalog`: other accounts and apps for the connection to IAM Identity Center, `IdpSettings`, and auto-discovery of the catalog
- [ ] `analytics/glue`: worker types with `.GRAVITON`, connections with `INSTANCE_URL` (Salesforce, Zendesk and more), `TargetNamespace`, retention and key of the log group of zero-ETL, and schedules for quality rules
- [ ] `analytics/redshift`: a final snapshot, restore and copies to another Region for serverless, IAM Identity Center, IPv6, and an own host name for a cluster
- [ ] `analytics/opensearch/serverless`: deletion protection, and a new key for a collection that exists
- [ ] `analytics/opensearch/ingestion`: "Attach to VPC", for DocumentDB and own servers as a source
- [ ] `analytics/opensearch/domain`: managed disaster recovery, the engine mode `OPTIMIZED`, pausing of snapshots, outgoing traffic through the VPC, and a write-only password
- [ ] `analytics/firehose`: tables and columns that Firehose makes by itself, when they are no longer a preview
- [ ] `analytics/kinesis`: queues, streaming tables and delivery to S3
- [ ] `analytics/lake-formation`: single users of IAM Identity Center, saved LF-Tag expressions in grants, and rights on a whole catalog
- [ ] `analytics/athena`: data catalogs of the type `FEDERATED`, and the engine DuckDB when it is no longer a preview
- [ ] `network/route53/profile`: `priority` for a second profile on a VPC, and DNSSEC, reverse DNS and the failure mode of DNS Firewall on the profile
- [ ] `storage/s3/standard`: `access_grants` for an attribute of the login and for one app of IAM Identity Center
- [ ] `storage/s3/files`: `forceDelete`, when the provider has it
- [ ] `storage/efs`: more than one copy
- [ ] `analytics/glue`: retention and key of the shared log groups `/aws-glue/crawlers` and `/aws-glue/iceberg-...`, best once per account and Region
- [ ] SAML and IAM Identity Center for OpenSearch Serverless (`aws_opensearchserverless_security_config`) in an account-settings module
- [ ] The service-linked role `AWSServiceRoleForAmazonOpenSearchService`, once per account, best in an account-settings module
- [ ] `aws_kinesis_account_settings` (On-demand Advantage) in an account-settings module. It commits the account to a minimum price
- [ ] `storage/s3/express`: a limit to the account for `lifecycle.s3.amazonaws.com`, when AWS documents one
- [ ] `network/waf`: payments by bots are in the provider, but not in the module yet
- [ ] `compute/ec2`: hibernation, and Linux users for Session Manager
- [ ] `compute/eks`: S3 Files with the add-on `efs`, network cards for machine learning (EFA) on nodes, and moving a cluster from `aws_key` to a key of yours
- [ ] `security/iam/role`: `sts:TagSession` for `capabilities.eks.amazonaws.com`, so that `compute/eks` needs no own role for capabilities
- [ ] `compute/lambda`: Kinesis consumers, and `S3ObjectStorageMode`, `ConsumptionMode`, `DirectS3Read` and `PropagateTags`, when the provider has them
- [ ] `compute/ecs`: `monitoring` for faster scaling, `earlySuccessCriteria`, thresholds of the circuit breaker, daemons that are not critical, type and speed of the disks of managed servers, and removing alarms, hooks and the default namespace, when the provider has them
- [ ] `compute/batch`: ECS Managed Instances (`managedInstancesProvider`), `updateToLatestImageVersion`, the ordered instance strategies, and `accessEntry` for EKS clusters that are not in `API` mode, when the provider has them
- [ ] `compute/lambda-microvm`: KMS key, size, hooks, build logs and x86, when the provider has them
- [ ] `compute/lambda-web`, `compute/lambda-microvm`: tags and fixed public addresses of the network connector, when the provider has them
- [ ] `network/cloudfront`: an origin for Lambda web functions with `signing_behavior = "always-amz-auth"`
- [ ] `account-settings/ecr`: copies of images that exist already, and of deletions
- [ ] `storage/backup`: the index for search in backups. `account-settings/backup`: incremental backups of DynamoDB
- [ ] `account-settings/bedrock`: audio in the logs, reset of the token vault key, and the form for Claude without the state
- [ ] `ai/bedrock`: tier, action and switch of the grounding check, input and output actions of topics, and Automated Reasoning
- [ ] `ai/knowledge-base`: an own resource for the policy in place of Cloud Control, a model and storage for `managed`, and stores in a VPC
- [ ] `ai/agentcore/gateway`: guardrails and time rules in policies (Dogwood), own resources for rate limits in place of Cloud Control, WAF, and private certificates
- [ ] `ai/agentcore/agent`: go back from Cloud Control to `aws_bedrockagentcore_harness` when the issues 49594 (search of all strategies), 51009 (remove the last tool) and 51711 (change of tags) are fixed
- [ ] `account-settings/bedrock`: every plan shows a change in Regions without video (issue 49569). `ai/bedrock`: a destroy with your own key can stop once (issue 51871)
- [ ] `ai/agentcore/agent`: hooks, IAM login for MCP servers by address, own resource for harness endpoints in place of Cloud Control, size and x86 of a
  runtime. The log group that AWS makes for an agent has no end date and no key
- [ ] `integration/ses`: the pricing plan, and storing sent mail in the archive
- [ ] `integration/api-gateway/rest`: portals, and routing rules for private domains
- [ ] `management/appconfig`: deletion protection of the account
- [ ] `security/ssm/patching` and `node-management`: an own role for State Manager (issue 51025). AWS is phasing out the way without it, no date yet
- [ ] `security/ssm/parameter-store`: changes of a secret without its value (issue 50182)

## Next

- [ ] `terragrunt` in the toolkit image (the owner of the toolkit does it). Until then `.github/workflows/pr.yml` installs it for the blueprints

## To decide

- [ ] `amplify`: stay on Amplify Hosting, or move to the new Amplify (Gen 3)? It is possible with Cloud Control, as in `security-hub`, but a static
  site cannot set security headers there
