# AWS AppConfig Module

Creates one AppConfig application: feature flags and settings that your apps read while they run, so that you change them without
a new release of the app. New content rolls out by itself, step by step, and CloudWatch alarms can take it back.

With only the required inputs you get an empty application. Add `environments` (who gets it) and `profiles` (what they get).

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each app, in each environment |
| Price while idle | None. You pay for each request and each configuration |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `environments[*].rollback_alarm_arns` | `observability/cloudwatch/alarm` `alarm_arns` | Takes a change back when the alarm rings |
| `profiles[*].s3.bucket_arn` | `storage/s3/standard` `arn` | Settings in a file |
| `profiles[*].parameter.arn` | `security/ssm/parameter-store` `arns` | Settings in a parameter |
| `profiles[*].secret.arn` | `security/secrets-manager` `arn` | Settings with secrets |
| `profiles[*].validator_function.arn` | `compute/lambda` `arn` | Your own check before a rollout |
| `extensions[*].notify[*]` | `integration/sns` `arn` | Who hears of a rollout |
| `roles.retrieval.kms_key_arns` | `security/kms` `arn` | Reads the encrypted sources |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the content |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a rollout that was taken back |

## Used by

No other module takes an output of this one yet.

## Values by environment

In dev and uat roll out at once, with the strategy `AppConfig.AllAtOnce`. In preprod and prod step by step, with your own strategy and `rollback_alarm_arns`. The flags have the same names everywhere.

## Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| profile
  source["S3, parameter or secret"] -->|"module.retrieval_role[0]"| profile["aws_appconfig_configuration_profile.this[name]"]
  profile -->|hosted.content| version["aws_appconfig_hosted_configuration_version.this[name]"]
  version -->|new version| deployment["aws_appconfig_deployment.this[profile/environment]"]
  strategy["aws_appconfig_deployment_strategy.this[name]"] --> deployment
  deployment --> environment["aws_appconfig_environment.this[name]"]
  alarm[Your CloudWatch alarms] -->|rollback_alarm_arns| environment
  environment -->|reader_policy_json| app[Your app]
  extension["aws_appconfig_extension_association.this[label/target]"] --> deployment
  deployment -->|events| rule["aws_cloudwatch_event_rule.alert[label]"] --> sns[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_appconfig_application.this` | Always | `application`, `environment`, `name`, `description` |
| `aws_appconfig_environment.this["<name>"]` | One for each entry | `environments` |
| `aws_appconfig_configuration_profile.this["<name>"]` | One for each entry | `profiles` |
| `aws_appconfig_hosted_configuration_version.this["<profile>"]` | For each profile with `hosted` | `profiles[*].hosted` |
| `terraform_data.content["<profile>"]` | With `hosted_configuration_version.this` | Makes a new version when `content` in your code changes |
| `aws_appconfig_hosted_configuration_version.first["<profile>"]` | In place of `this`, with `changed_by_hand` | `profiles[*].hosted.changed_by_hand` |
| `aws_appconfig_deployment.this["<profile>/<environment>"]`, or `.first[...]` with `changed_by_hand` | One for each entry | `profiles[*].deploy_to` |
| `aws_appconfig_deployment_strategy.this["<name>"]` | One for each entry | `strategies` |
| `aws_lambda_permission.validator["<profile>"]` | With `validator_function` | Lets AppConfig of this account call the function |
| `aws_appconfig_extension.this["<label>"]` | For each entry without `arn` | `extensions` |
| `aws_appconfig_extension_association.this["<label>/<target>"]` | One for each entry of `attach_to` | `extensions` |
| `module.retrieval_role[0]`, `module.monitor_role[0]`, `module.extension_role[0]` | Only when needed | `roles` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_appconfig_extension_association.events[0]` | With `alerts` | Makes AppConfig send its events |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |

A deployment waits for the extensions, so that they also see the first one.

### Environments are not `environment`

`environment` is `dev`, `staging` or `prod`, and part of the name. `environments` are the groups inside AppConfig that get a
deployment together, such as `web` and `workers`. One is enough for most applications: `{ prod = {} }`.

### Where the content is

Each profile has exactly one source.

| Source | For | A new version is deployed when |
| --- | --- | --- |
| `hosted` (recommended) | Flags and settings in your code. Free, up to 2 MB | You change `content`. Nothing else to do |
| `s3` | Large or generated files. The bucket needs versioning | You pass the new version ID of the file as `version` |
| `parameter` | A value of SSM Parameter Store | You pass the new version number, such as the `version` of the resource |
| `secret` | **Everything secret** | You pass the new version ID of the secret |

- **Never write a secret into `hosted.content`.** Content is in the Terraform state, and everybody who can read the state sees it. Store
  it in Secrets Manager and use `secret = { arn }`: then only the ARN is in the state.
- `parameter`, `s3` and `secret` work only for `freeform`, never for flags.
- A secret must be in this account and Region, because AppConfig finds it by its name.

### New content

1. You change `content` and apply.
2. Terraform makes a new version and starts a deployment to every environment in `deploy_to`. Then it deletes the old version.
3. Terraform does not wait until the deployment is done.

- **One deployment at a time in each environment.** The others wait, at most 30 minutes, then the apply fails. So all other deployments of
  one apply to the same environment must together take less than 30 minutes, with the time to watch alarms. With the default strategy that is
  three profiles. For more use an own strategy with shorter `bake_minutes`, or apply again: it goes on where it stopped.
- `version_label` must be new for each content, because for a moment both versions exist.
- A new `strategy` or a new key also deploys the same content again.
- AWS adds `_createdAt` and `_updatedAt` to feature flags when it stores them. Terraform therefore compares only the content in your code with the
  one that it deployed before (`ignore_changes = [content]`). Nothing is hidden: a stored version cannot be changed in AWS.

| `strategy` | Rolls out in | Then watches alarms for |
| --- | --- | --- |
| `AppConfig.AllAtOnce` (default) | At once | 10 minutes |
| `AppConfig.Linear50PercentEvery30Seconds` | 1 minute. Only for tests | 1 minute |
| `AppConfig.Canary10Percent20Minutes` | 20 minutes. AWS recommends it for production | 10 minutes |
| `AppConfig.Linear20PercentEvery6Minutes` | 30 minutes. AWS recommends it for production | 30 minutes |
| A key of `strategies` | `duration_minutes`, with `growth_percent` more at each step | `bake_minutes` |

For production choose a slow strategy with `rollback_alarm_arns`.

### Flags that people change in the console

Set `changed_by_hand = true` in `hosted`. Terraform then makes only the **first** version and its deployment. After that people change
and deploy flags in the console, and Terraform never overwrites them.

- Later changes of `content`, `strategy` and the key are ignored for this profile. A new key works from the next deployment in the console,
  where you choose it. See [A new key](#a-new-key).
- Switching from `true` to `false`, or back, deploys the `content` of your code once. Copy the current flags into the code before.
- Give people the right to change only this profile: `appconfig:CreateHostedConfigurationVersion` and `appconfig:StartDeployment`, and the
  rights on the key in [Key policy](#key-policy).
- To remove or replace such a profile, first delete the versions that people made, see [What can fail](#what-can-fail).

### Rollback

AppConfig goes back to the last content when one of `rollback_alarm_arns` fires during a deployment or the time after it.

- **`INSUFFICIENT_DATA` also rolls back.** Use alarms with `treat_missing_data = "notBreaching"`, or a new alarm stops every deployment.
- An alarm with its actions turned off does not roll back.
- **Terraform does not see a rollback.** The plan shows no change, but the apps have the old content. Use `alerts`, correct the content and apply.
- Go back by hand within 72 hours: `aws appconfig stop-deployment --allow-revert --application-id <id> --environment-id <id>
  --deployment-number <number>`. The IDs are outputs, `aws appconfig list-deployments` shows the number.

### How an app reads it

1. Give its role `reader_policy_json["<environment>"]`. It reads all profiles of this one environment.
2. Run the [AppConfig agent](https://docs.aws.amazon.com/appconfig/latest/userguide/appconfig-agent.html): a layer for Lambda, a
   container for ECS and EKS. It keeps the content in memory and asks for news.
3. Read `http://localhost:2772/applications/<application>/environments/<environment>/configurations/<profile>`, with names or IDs.

The first name is `<application>-<environment>-<name>`, such as `shop-prod-settings`.

### Checks before a deployment

| Input | Checks |
| --- | --- |
| `json_schema` | The form of freeform content. JSON Schema draft 4 |
| `validator_function` | Anything your Lambda function can check, in at most 15 seconds. It throws an error to stop the deployment |

AWS checks feature flags by itself. A failed check stops the apply, and the apps keep the old content.

### Extensions

An extension runs at a point of the workflow, for example to save a copy or to tell a team.

| You want | Use |
| --- | --- |
| An extension that exists | `arn`, such as `arn:aws:appconfig:<region>::extension/AWS.AppConfig.DeploymentNotificationsToSns/1` with `parameters = { topicArn = ... }` |
| To run your Lambda function | `functions = { PRE_START_DEPLOYMENT = "<function ARN>" }` |
| Messages to a topic, queue or the default event bus | `notify = { ON_DEPLOYMENT_COMPLETE = "<ARN>" }`. The topic or queue must allow `appconfig.amazonaws.com` |

- Points for `functions`: `PRE_CREATE_HOSTED_CONFIGURATION_VERSION` and `PRE_START_DEPLOYMENT` can change or stop it, `AT_DEPLOYMENT_TICK`
  can roll it back. `ON_DEPLOYMENT_START`, `_STEP`, `_BAKING`, `_COMPLETE` and `_ROLLED_BACK` only tell. `notify` takes only the last five.
- A changed extension gets a new name with a new ending, and its associations follow in the same apply.

### Key policy

AppConfig uses the key with the rights of the caller, so the normal policy of `security/kms` is enough.

| Who | Needs on `kms_key_arn` |
| --- | --- |
| The role that runs Terraform | `kms:GenerateDataKey`, `kms:Decrypt`, `kms:DescribeKey` |
| People who change flags in the console | `kms:GenerateDataKey`, `kms:Decrypt` |
| An app | `kms:Decrypt`. It is in `reader_policy_json` |
| The role that reads `s3`, `parameter` and `secret` | `kms:Decrypt` on the key of the source. Put this key into `roles.retrieval.kms_key_arns` when it is another one |

### A new key

Content that is live stays encrypted with the key of its deployment. So in one change:

1. Set the new `kms_key_arn`, or `encryption = "aws_key"`, and put the old key into `old_kms_key_arns`. `reader_policy_json` then allows both keys.
2. Profiles with `changed_by_hand` are not deployed again. Deploy them yourself in the console with the new key.
3. When every profile was deployed with the new key, remove the old one from `old_kms_key_arns`.

Without `old_kms_key_arns` the apps get `AccessDeniedException` until the new deployment is done.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | AppConfig has no resource policy. Make a role in this account with `reader_policy_json` that the app in the other account may assume. The agent can do this with a [manifest](https://docs.aws.amazon.com/appconfig/latest/userguide/appconfig-agent-how-to-use-additional-features-multi-account.html) |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS. Call the module once more there with the same `profiles` |

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_appconfig_application` | `name`, `description` | `application`, `environment`, `name`, `description` |
| `aws_appconfig_environment` | `name`, `description`, `monitor` | `environments`, `roles.monitor` |
| `aws_appconfig_configuration_profile` | `name`, `description`, `type`, `location_uri`, `validator` | `profiles` |
| | `retrieval_role_arn`, `kms_key_identifier` | `roles.retrieval`, `kms_key_arn` |
| `aws_appconfig_hosted_configuration_version` | `content`, `content_type`, `version_label` | `profiles[*].hosted` |
| | `description` | Not used, see [Not covered](#not-covered) |
| `aws_appconfig_deployment_strategy` | `name`, `description`, `deployment_duration_in_minutes`, `growth_factor`, `growth_type`, `final_bake_time_in_minutes` | `strategies` |
| | `replicate_to` | Always `NONE`, see [Not covered](#not-covered) |
| `aws_appconfig_deployment` | `configuration_version`, `deployment_strategy_id`, `kms_key_identifier` | `profiles[*].deploy_to`, `kms_key_arn` |
| | `description` | Not used, see [Not covered](#not-covered) |
| `aws_appconfig_extension` | `name`, `description`, `action_point`, `parameter` | `extensions` |
| `aws_appconfig_extension_association` | `extension_arn`, `resource_arn`, `parameters` | `extensions` |
| `aws_lambda_permission` | All that is needed | `validator_function` |
| All | `tags` | `tags` plus the governance tags. Versions and associations have no tags |
| | `region` | Not an input: the Region of the provider |

### Not covered

| Left out | Reason |
| --- | --- |
| Systems Manager documents as a source | AWS does not encrypt them. Use `hosted` |
| CodePipeline as a source | The pipeline makes the deployments, not Terraform. Pass the outputs of this module to it |
| `replicate_to = "SSM_DOCUMENT"` | Only a copy of the strategy. It is in your code |
| `description` of a version and a deployment | A new text would deploy again. Use `version_label` |
| `description` and `required` of an extension parameter | Every parameter of an own extension gets its value here |

### What this module cannot set

The Terraform provider has no argument for these (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Deletion protection, for the whole account and Region | `aws appconfig update-account-settings --deletion-protection Enabled=true,ProtectionPeriodInMinutes=60` | Turn it on in production. AWS then refuses to delete an environment or profile that an app read in the last hour, also from Terraform |
| Vended metrics, for the whole account and Region | `aws appconfig update-account-settings --vended-metrics Enabled=true` | Only if you need them |
| Profiles for AI models and prompts (`AWS.AppConfig.AIModelInvocation`, `AWS.AppConfig.AIPrompt`) | Console or AWS CLI | Or use `freeform` with your own schema |
| Experiments (A/B tests) | Console, AWS CLI or CloudFormation | They need a flag, which this module can make |
| Values for `PRE_START_DEPLOYMENT` that differ for each deployment (`DynamicExtensionParameters`) | `aws appconfig start-deployment` | Use `parameters` of the extension |

### What Terraform does not show

- A deployment that is still running, rolled back or reverted, and new versions of a profile with `changed_by_hand`. Look in the console,
  or use `alerts`.

## Security & Compliance Guardrails

- **Secrets stay out of the state** when you use `secret`. The module never reads the value.
- **Least privilege.** An app reads only its environment. The role for sources reads only the files, parameters and secrets that you name.
- `*` is used only where AWS has no other way: `s3:ListAllMyBuckets` for S3 sources, and `cloudwatch:DescribeAlarms`, because AWS
  needs it for composite alarms.
- The three roles trust `appconfig.amazonaws.com` without a condition on the account. AWS shows this trust and names no condition that AppConfig
  supports. Only somebody of this account with `iam:PassRole` can give such a role to AppConfig.
- The role for functions has `lambda:InvokeFunction` and `lambda:InvokeAsync`, because AppConfig asks for both.
- **Skipped scanner rule:** `AWS-0067` on `aws_lambda_permission.validator` wants a source ARN. The profile needs the permission before it
  has an ARN, and AWS does not say which ARN it sends. The permission is limited to this account.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has it only as a setting of the whole account and Region, and the provider cannot set it. See [What this module cannot set](#what-this-module-cannot-set) |
| Backup and recovery | The content is in your code. AWS Backup does not support AppConfig. A finished deployment can be taken back for 72 hours |
| KMS encryption | Your key by default for hosted content and all deployments, `aws_key` as a choice. No `off`: AWS always encrypts |
| Encryption in transit | AppConfig has only HTTPS |
| Logs | No log group. CloudTrail records every change, and reads as data events |
| Alarms and alerts | No alarm: AWS documents no metric for one application. `alerts` for deployments, off by default. Your alarms roll back a deployment |
| IAM | Three small roles, only when needed. Extend or replace each one in `roles`. `reader_policy_json` for apps |
| Public access | Never |
| High availability | More than one zone, managed by AWS. The agent keeps the last content when AppConfig cannot be reached |
| Secrets | Only by ARN |
| Cost | Nothing while idle. AWS charges for each request and each new content that an app gets. The agent keeps this low. See [prices](https://aws.amazon.com/systems-manager/pricing/) |

### Alerts

Off by default. Each entry sends its events to one SNS topic. `environments` limits it, `enabled = false` pauses it.

| Event | When | In the default |
| --- | --- | --- |
| `rolled_back` | An alarm, an extension or a person took a deployment back | Yes |
| `started`, `completed` | Each deployment | No |

AppConfig sends events only with an extension of AWS, which the module attaches to the application. The topic must allow
`events.amazonaws.com`, and so must its key. The complete example shows both.
The rule for `rolled_back` takes the name `On Deployment Rollback` from the [list of AWS](https://docs.aws.amazon.com/eventbridge/latest/ref/events-ref-appconfig.html), and also `On Deployment Rolled Back`, because the extension calls it so.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and AppConfig was in no AWS list of retired services.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

1. `settings` has two environments and every kind of source: `limits` in the code with both checks, `flags` that people change in the
   console, `prices` from S3, `opening-hours` from Parameter Store and `partner-login` from Secrets Manager.
2. Two alarms roll back a deployment of `web`, two extensions and two alerts tell the team.
3. `web_role` is the role of an app that reads the environment `web`.

**Two steps:** apply, then store the value of the secret and upload `prices.json`, then set `partner_login_version` and `prices_version`
and apply again. The bucket, parameter, alarms, functions, policies and the role `appconfig-alarms` must exist before. All IDs are placeholders.

`old_kms_key_arns` is only there to show it: a new application has no old key. These cannot be combined: `kms_key_arn` with `encryption = "aws_key"`; `version` with `hosted`; `json_schema` with `feature_flags`; `arn`
with `functions` or `notify` in one extension; `role` with other settings of the same role.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 64 characters | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `description` | What the application is for | `string` | `null` | No |
| `encryption` | `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `old_kms_key_arns` | Keys used before, so that apps can still read what was deployed with them. See [A new key](#a-new-key) | `list(string)` | `[]` | No |
| `environments` | Name to `{ description, rollback_alarm_arns = [] }`, at most 5 alarms | `map(object({...}))` | `{}` | No |
| `profiles` | Name to `{ description, type = "freeform", hosted = { content, content_type = "application/json", version_label, changed_by_hand = false }, s3 = { bucket_arn, key }, parameter = { arn }, secret = { arn }, json_schema, validator_function = { arn }, deploy_to = { <environment> = { strategy = "AppConfig.AllAtOnce", version } } }`. `type` is `freeform` or `feature_flags`. See [Where the content is](#where-the-content-is) | `map(object({...}))` | `{}` | No |
| `strategies` | Name to `{ description, duration_minutes, growth_percent, growth_type = "LINEAR", bake_minutes = 10 }`. `growth_type` is `LINEAR` or `EXPONENTIAL` | `map(object({...}))` | `{}` | No |
| `extensions` | Label to `{ arn, description, functions = {}, notify = {}, parameters = {}, attach_to = ["application"] }`. See [Extensions](#extensions) | `map(object({...}))` | `{}` | No |
| `roles` | `{ retrieval, monitor, extension }`, each `{ role = { arn }, managed_policy_arns = [], permissions_boundary_arn }`, and `kms_key_arns` in `retrieval` | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["rolled_back"], environments = [], enabled = true }`, see [Alerts](#alerts) | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the application, for the agent, CodePipeline and the AWS CLI | No |
| `arn` | ARN of the application | No |
| `environment_ids` | Environment to its ID, for the same use | No |
| `profile_ids` | Profile to its ID, for the same use | No |
| `strategy_ids` | Own strategy to its ID, for a pipeline | No |
| `reader_policy_json` | Environment to the policy that reads it. For `inline_policies` of `security/iam/role` | No |
| `retrieval_role_arn` | Role that reads the sources, for a bucket or key policy. `null` when everything is hosted | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | The application is renamed in place. **Apps that use the name must change it at the same time.** Roles, strategies and rules are made again |
| `hosted.content`, `content_type`, `version_label` | A new version and a new deployment |
| `strategy`, `version` | A new deployment. Not for profiles with `changed_by_hand` |
| `kms_key_arn`, `encryption` | A new deployment, except with `changed_by_hand`. **Name the old key in `old_kms_key_arns`**, see [A new key](#a-new-key) |
| The source or `type` of a profile | **The profile is replaced.** Give it a new name, and remove the old one later |
| A key of `environments` or `profiles` | A new environment or profile. **Apps that still read the old one get an error** |
| An entry of `deploy_to` removed | Nothing in AWS: the last content stays live |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `ConflictException` after 30 minutes | Another deployment to the same environment still runs | Apply again when it is done, or use a shorter strategy |
| `BadRequestException` at a deployment | `json_schema`, the function or an extension refused the content | Read the message and correct the content |
| Every deployment rolls back | An alarm has no data | [Rollback](#rollback) |
| The app gets `ResourceNotFoundException` | Nothing was deployed to this environment, or a wrong name | Look at `deploy_to` |
| `AccessDeniedException` with KMS in the text | The role of the app lacks the right on the key | Use `reader_policy_json` |
| Delete of an environment fails | A deployment still runs, or deletion protection is on | Wait, or stop the deployment |
| Delete of a profile fails: "there are still hosted configuration versions" | People made versions in the console, which Terraform does not know | Delete them with `aws appconfig delete-hosted-configuration-version`, then apply again |

### Quotas

100 applications, 100 profiles and 20 environments for each application, 20 strategies in the Region, 2 MB for hosted content (up to 4 MB
on request), 1 MB for a file in S3 (another page of AWS says 2 MB), 5 alarms for each environment. AWS can raise most of them. See
[the quotas](https://docs.aws.amazon.com/general/latest/gr/appconfig.html).

### Not confirmed

- That a rollback still works after Terraform deleted the old version. Apps get the old content back, as a user reports in the
  [provider issue 20273](https://github.com/hashicorp/terraform-provider-aws/issues/20273), but AWS does not say it. Your code in Git always has the old content.
- That AppConfig sends the account ID when it calls a `validator_function`. If not, the check fails with an access error.
- That AWS gives an SSM parameter ARN back unchanged as the address of a profile. If not, each plan replaces the profile.

### Sandbox test

`tests/sandbox` creates an application with your key, three profiles, deployments and an alert, then applies the same again, which must change
nothing, then changes the content and adds an extension, then makes a profile with a parameter as its source. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`, where deletion protection of the account must be off.
- The KMS key stays in "Pending deletion" for 7 days.
- It does not test alarms, functions, S3, secrets, or if messages arrive.

## AWS References

- AppConfig: <https://docs.aws.amazon.com/appconfig/latest/userguide/what-is-appconfig.html>
- Sources: <https://docs.aws.amazon.com/appconfig/latest/userguide/appconfig-creating-configuration-profile.html>
- Format of flags: <https://docs.aws.amazon.com/appconfig/latest/userguide/appconfig-type-reference-feature-flags.html>
- Checks: <https://docs.aws.amazon.com/appconfig/latest/userguide/appconfig-creating-configuration-and-profile-validators.html>
- Strategies: <https://docs.aws.amazon.com/appconfig/latest/userguide/appconfig-creating-deployment-strategy.html>
- Rollback: <https://docs.aws.amazon.com/appconfig/latest/userguide/monitoring-deployments.html>
- Encryption: <https://docs.aws.amazon.com/appconfig/latest/userguide/appconfig-security.html>
- Extensions: <https://docs.aws.amazon.com/appconfig/latest/userguide/working-with-appconfig-extensions.html>
- Deletion protection: <https://docs.aws.amazon.com/appconfig/latest/userguide/deletion-protection.html>
