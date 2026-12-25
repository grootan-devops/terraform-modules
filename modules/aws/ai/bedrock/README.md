# AWS Bedrock Guardrail and Model Profiles Module

Creates two things for apps that use AI models on Amazon Bedrock:

- **One guardrail.** It checks what users send and what the model answers, and stops or masks what breaks your rules.
- **Model profiles**, as many as you want. An app calls a model through its profile, and the tags of the profile show what this app costs.

With only the required inputs you get a guardrail with your KMS key that blocks harmful content (hate, insults, sexual content, violence,
misconduct) and attacks on the prompt, and a published version of it. No text leaves your Region, no other account can use it, and there are
no model profiles and no alarms.

> **A guardrail does nothing until a call names it.** Each app must send its ID and version with every model call. To put it on every model call
> of the account, use [`account-settings/bedrock`](../../account-settings/bedrock).
>
> **You pay for each text that is checked**, for each kind of rule, also when nothing is blocked. AWS lists no
> price for a guardrail that nobody calls. See [prices](https://aws.amazon.com/bedrock/pricing/).

### Architecture & Managed Resources

```mermaid
flowchart LR
  key["security/kms"] -->|kms_key_arn| guardrail[aws_bedrock_guardrail.this]
  rules["guardrail: filters, topics, words, personal data, patterns"] --> guardrail
  guardrail -->|"a copy for each change of the rules"| version[aws_bedrock_guardrail_version.this]
  other["shared_with: organization or units"] --> policy[aws_bedrock_guardrail_resource_policy] --> guardrail
  models[models] -->|model_arn| profile[aws_bedrock_inference_profile.this]
  version -->|"arn, guardrail_version"| agent["ai/agentcore/agent, or an app"]
  profile -->|"model_arns, model_invoke_arns"| agent
  version -->|"arn, guardrail_version"| account["account-settings/bedrock"]
  guardrail --> alarms[observability/cloudwatch/alarm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_bedrock_guardrail.this[0]` | Unless `guardrail = null` | `guardrail`, `encryption`, `kms_key_arn` |
| `aws_bedrock_guardrail_version.this[0]` | Unless `publish_version = false` | `guardrail.publish_version`, `guardrail.version_description` |
| `aws_bedrock_guardrail_resource_policy.guardrail[0]` | With `shared_with` | `shared_with` |
| `aws_bedrock_guardrail_resource_policy.profile` | With `shared_with` and the Standard tier, one for each Region of the guardrail profile | `share_guardrail_profiles` |
| `aws_bedrock_inference_profile.this` | One for each entry | `models` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| A safe start | Nothing. All filters are on |
| Fewer false alarms | A lower `strength` for one filter, such as `INSULTS = { strength = "MEDIUM" }` |
| To see first what a rule would stop | `input = "detect"`, `output = "detect"` |
| Hide mail addresses and phone numbers | `personal_data = { EMAIL = { input = "mask", output = "mask" } }` |
| Hide your own numbers, such as a customer number | `patterns` |
| No talk about a subject | `denied_topics` |
| Never say a word, such as a secret project name | `blocked_words` |
| Answers only from your documents | `grounding_check`. The app must send the source and the question |
| Languages other than English, French and Spanish, or code | `tier = "STANDARD"` |
| Images | `content = ["TEXT", "IMAGE"]` in a filter |
| Costs for each app or team | One entry in `models` for each |
| Only costs, no guardrail | `guardrail = null` and `models` |

#### Rules

The words of AWS have capital letters (`HATE`, `HIGH`, `EMAIL`), as in its docs. `input` is what the user sends, `output` is what the model answers.
Each one is:

| Value | What happens |
| --- | --- |
| `block` (default) | The whole text is replaced with `blocked_input_message` or `blocked_output_message` |
| `mask` | Only the found part is replaced, such as `{EMAIL}`. Only in `personal_data` and `patterns` |
| `detect` | Nothing is changed. The trace of the call shows what was found |
| `off` | Not checked, and not charged |

| Field of `guardrail` | Default | What it takes |
| --- | --- | --- |
| `content_filters` | All six on, `HIGH` | `HATE`, `INSULTS`, `MISCONDUCT`, `SEXUAL`, `VIOLENCE`, `PROMPT_ATTACK`, each with `input`, `output`, `strength`, `output_strength` (default: the same as `strength`) and `content` (`TEXT`, `IMAGE`) |
| `denied_topics` | None | Name to `definition` and 1 to 5 `examples`. At most 30. Always blocked, on both sides |
| `blocked_words` | None | `words`: phrases of one to three words, with one `input` and `output` for all. Capital letters do not matter |
| `profanity` | Off | `{}` turns on the list of bad words that AWS keeps up to date |
| `personal_data` | None | Type to `input` and `output`. The types are listed [below](#personal-data) |
| `patterns` | None | Name to `regex`, `description`, `input` and `output`. At most 30 |
| `grounding_check` | Off | `grounding` (is the answer in the source) and `relevance` (does it answer the question), 0 to 0.99. A score **below** it is blocked |
| `tier`, `cross_region` | `CLASSIC` | See [Tiers](#tiers) |
| `blocked_input_message`, `blocked_output_message` | A short sentence in English | What the user sees |
| `name`, `description` | The base name | An own name, when the base name has more than 50 characters |
| `publish_version`, `version_description` | `true` | See [Versions](#versions) |

- **A content filter that you leave out stays on.** Turn one off with `input = "off"` and `output = "off"`.
- `strength = "HIGH"` also stops texts for which AWS is not sure. It finds the most and has the most false alarms.
- `PROMPT_ATTACK` checks only the input. With `InvokeModel`, the app must mark the text of the user with
  [input tags](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-tagging.html). Without them, AWS finds no attack.
- **The filters do not look at tool calls and tool results.** An agent that reads a web page or a ticket with a tool can still get an attack
  from there, and personal data in it is not masked. Send such a text through the `ApplyGuardrail` API first.
- **Topics are sent in the order of their names.** AWS says that another order can give another result. If two topics overlap, choose names in the
  order you want.
- `denied_topics` is for subjects, not for words. Describe the subject. Do not write an instruction or an exception in `definition`.

#### Personal data

`ADDRESS`, `AGE`, `AWS_ACCESS_KEY`, `AWS_SECRET_KEY`, `CA_HEALTH_NUMBER`, `CA_SOCIAL_INSURANCE_NUMBER`, `CREDIT_DEBIT_CARD_CVV`,
`CREDIT_DEBIT_CARD_EXPIRY`, `CREDIT_DEBIT_CARD_NUMBER`, `DRIVER_ID`, `EMAIL`, `INTERNATIONAL_BANK_ACCOUNT_NUMBER`, `IP_ADDRESS`, `LICENSE_PLATE`,
`MAC_ADDRESS`, `NAME`, `PASSWORD`, `PHONE`, `PIN`, `SWIFT_CODE`, `UK_NATIONAL_HEALTH_SERVICE_NUMBER`, `UK_NATIONAL_INSURANCE_NUMBER`,
`UK_UNIQUE_TAXPAYER_REFERENCE_NUMBER`, `URL`, `USERNAME`, `US_BANK_ACCOUNT_NUMBER`, `US_BANK_ROUTING_NUMBER`,
`US_INDIVIDUAL_TAX_IDENTIFICATION_NUMBER`, `US_PASSPORT_NUMBER`, `US_SOCIAL_SECURITY_NUMBER`, `VEHICLE_IDENTIFICATION_NUMBER`

- AWS finds them with a model, so it can miss one. Use `patterns` for a format that must never pass.
- **Masking does not reach the logs.** The log of model calls keeps the full text that the user sent, and the trace of a call has the real value. Who may
  read the logs, and for how long they stay, is set in [`account-settings/bedrock`](../../account-settings/bedrock).

#### Versions

A version is a copy of the rules that never changes. `arn` and `guardrail_version` belong together: give both to the app.

| What you do | What happens |
| --- | --- |
| Change a rule, a message, the tier or the key | The guardrail changes, and Terraform publishes a **new version** with the next number |
| Change the name, description, tags, alarms or `shared_with` | No new version |
| Change `version_description` | A new version |
| Set `publish_version = false` | `guardrail_version` is `DRAFT`. Every change counts at once for all callers. Good for tests |

- **The old version stays.** An agent or app with a fixed number keeps its rules until you give it the new number. In the same stack this happens in the
  same apply, through the output. In another stack you do it when you are ready.
- **Go back:** give the app the old number again. No change of this module is needed.
- The plan shows the old version as "destroyed". It only leaves the state; AWS keeps it.
- **AWS keeps at most 20 versions of a guardrail**, and the next change of a rule fails above that. Delete old ones that nobody uses:

  ```bash
  aws bedrock list-guardrails --guardrail-identifier <guardrail ARN>
  aws bedrock delete-guardrail --guardrail-identifier <guardrail ARN> --guardrail-version <number>
  ```

- The description of a version ends with a short code of its rules, such as `(rules 003a3d30)`. The same rules have the same code.
- `guardrail = null` and `terraform destroy` delete the guardrail **with all its versions**. Calls that name it then fail.

#### Tiers

`tier` counts for the content filters and the denied topics.

| | `CLASSIC` (default) | `STANDARD` |
| --- | --- | --- |
| Where texts are checked | In your Region | In one of several Regions of the same part of the world. AWS needs this for the tier |
| Languages | English, French, Spanish | [Many more](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-supported-languages.html) |
| Attacks that ask for the system prompt | Not found | Found |
| Harmful content inside code | Not found | Found |
| Characters in the `definition` of a topic | 200 | 1000 |
| Grounding check | Classic | Classic. See [What this module cannot set](#what-this-module-cannot-set) |

- The default is `CLASSIC`, because texts stay in your Region. AWS finds more with `STANDARD`. AWS charges nothing extra for the other Regions.
- With `STANDARD` the module picks the guardrail profile of AWS for your Region, and names each of its Regions in the policies:

| Your Region | Profile | Texts can go to |
| --- | --- | --- |
| `us-east-1`, `us-east-2`, `us-west-2` | `us.guardrail.v1:0` | These three. `us-west-1` adds itself |
| `eu-central-1`, `eu-north-1`, `eu-west-1`, `eu-west-3` | `eu.guardrail.v1:0` | These four. `eu-south-1` and `eu-south-2` add themselves, `il-central-1` adds itself and `eu-south-1` |
| `eu-west-2` | `uk.guardrail.v1:0` | Only London |
| `ap-southeast-2` | `au.guardrail.v1:0` | Only Sydney. `apac.guardrail.v1:0` is possible with `cross_region` |
| `ca-central-1` | `ca.guardrail.v1:0` | `ca-central-1`, `ca-west-1` |
| Other Regions of Asia, `me-central-1` | `apac.guardrail.v1:0` | 6 to 10 Regions of Asia and the Pacific. `me-central-1` adds itself |
| `us-gov-east-1`, `us-gov-west-1` | `us-gov.guardrail.v1:0` | Both |

- For another profile, or if AWS changes this list: `cross_region = { profile = "<ID>", regions = [...] }`. In a Region that is not in the list the plan
  stops until you set it. Checked on 2026-12-25, see [the list of AWS](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-cross-region-support.html).
- Going back to `CLASSIC` works in place. Shorten long definitions first.

#### Model profiles

An app uses the ARN in `model_arns` in place of the model ID. Everything else in the call stays the same.

- `model_arn` is one of these:
  - a model in your Region: `arn:aws:bedrock:eu-central-1::foundation-model/<model ID>`
  - a cross-Region profile of AWS: `arn:aws:bedrock:eu-central-1:<your account>:inference-profile/<profile ID>`. Many new models work only like this
- **The role of the app needs all ARNs in `model_invoke_arns`**, not only the profile: AWS also checks the right on the model in each Region where it can run.
- **Costs:** the tags of a profile (`tags`, the ones of the entry, and the governance tags) show up in Cost Explorer after somebody turns them on as
  [cost allocation tags](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/activating-tags.html) in the management account. That can take a day.
- **A change of `model_arn` or `description` makes a new profile with a new ARN.** The new one is made first, and what uses the output in the same stack moves
  before the old one goes. An app in another stack with the old ARN stops working. For such an app, add a second entry with the new model, move the app,
  then remove the old entry.
- The name ends with a short code of the model and the description, so that both can exist for a moment.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Guardrail: `shared_with` for your organization or its units, see below. Model profile: AWS has no way to share it. Make one in each account |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. A guardrail works only for calls in its own Region |
| Copy it to other Regions | AWS has no copy. Call the module in each Region with the same `guardrail` value |

To use the guardrail from other accounts:

1. Set `shared_with` with the ID of your organization, or with some of its units in `unit_ids`. Units below a unit are included.
2. In the other account, give the role the policy in `guardrail_policy_json`. Without it the role gets nothing.
3. With `customer_key`, let the other accounts use the key too: `kms:Decrypt` in `key_policy_statements` of `security/kms`, for `*` with the same conditions. The
   complete example shows it. Use such a key only for the shared guardrail, because the other accounts may decrypt what it encrypts.
4. The app sends the **ARN** of the guardrail as its ID, and the version.

**Who gets in:** every role and user in an account of that organization or unit that also has the right in its own account.

- **AWS cannot share a guardrail with a single account or role**, and not outside your organization. AWS accepts only a few forms of this policy, and the module writes
  exactly these: `Principal` `*` with `aws:PrincipalOrgID`, and with `unit_ids` also `aws:PrincipalOrgPaths`.
- **A single role is kept in or out only by its own IAM policy.** Give `guardrail_policy_json` only to the roles that need it. Remember that a role with a wide
  policy, such as `bedrock:*`, gets in too.
- The others can use every version. They cannot read the rules: the module does not give `bedrock:GetGuardrail`, because AWS needs only `bedrock:ApplyGuardrail`
  to use or enforce a guardrail.
- The account of the guardrail must be in that organization. Its own roles need only their IAM policy, not `shared_with`.
- **A guardrail that AWS Organizations puts on many accounts** must be shared with the whole organization: set only `organization_id`, no `unit_ids`. AWS asks
  for this; it is not confirmed if units are enough. Use a number as version, not `DRAFT`. Share it **before** you attach the policy of the organization: AWS
  checks only then. If you share it later, attach that policy again. With `STANDARD` the guardrail profiles must be shared too.
- **With `STANDARD`, the other accounts also need a policy on the guardrail profile of AWS in each Region.** The module writes all of them through the Region of
  the guardrail, as AWS wants it. In the Regions themselves they would have no effect. **There is only one such policy for a profile and Region in the whole account.** If two calls of this
  module share a guardrail with `STANDARD`, the last apply wins, and turning off one takes it from both. Set `share_guardrail_profiles = false` in all calls but one,
  and name there everybody who uses one of them.

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| Any rule, message, `tier`, `cross_region` | In place, with a new version. Callers of `DRAFT` get it at once |
| `application`, `environment`, `name` | The guardrail gets a new name in place. **New model profiles with new ARNs**, and new alarms |
| `guardrail.name`, `description`, `tags` | In place |
| `encryption`, `kms_key_arn` | In place, with a new version. Keep the old key until nobody uses an old version. That AWS takes a key away when you go to `aws_key` is not confirmed |
| `guardrail = null` | **The guardrail and all versions are deleted** |
| `models`: label, `model_arn`, `description` | New profile with a new ARN. The old one goes at the end of the apply |
| `shared_with`, `alarms`, tags of a model | In place |

No input replaces the guardrail, so its ID and ARN stay the same. Do not set `depends_on` on this module: the Region is then unknown in some plans, and
the plan fails with `shared_with` and `STANDARD`.

#### Why the plan stays empty

- Topics, examples, words, personal data and patterns are sent **sorted**. The order in your code does not matter.
- The provider compares these lists by position, and keeps the old value at that position for a field that is not set. A new entry in the middle could then get the
  action, description or examples of its neighbour. So the module always sets every such field. This is why a topic needs at least one example, and why a pattern
  without a description gets `Pattern <name>`.
- The provider sends all rules with each change, so AWS never mixes two rules.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_bedrock_guardrail` | `name`, `description` | `guardrail.name`, `guardrail.description` |
| | `blocked_input_messaging`, `blocked_outputs_messaging` | `guardrail.blocked_input_message`, `guardrail.blocked_output_message` |
| | `kms_key_arn` | `encryption`, `kms_key_arn` |
| | `content_policy_config.filters_config` | `guardrail.content_filters`: `*_action` and `*_enabled` from `input` and `output`, `*_strength`, and `*_modalities` from `content` |
| | `content_policy_config.tier_config`, `topic_policy_config.tier_config` | `guardrail.tier`, one for both |
| | `cross_region_config` | `guardrail.tier`, `guardrail.cross_region` |
| | `topic_policy_config.topics_config` | `guardrail.denied_topics`. `type` is always `DENY`, the only value |
| | `word_policy_config.words_config` | `guardrail.blocked_words` |
| | `word_policy_config.managed_word_lists_config` | `guardrail.profanity`. `type` is always `PROFANITY`, the only value |
| | `sensitive_information_policy_config.pii_entities_config` | `guardrail.personal_data`. `action` is the stronger one of `input` and `output` |
| | `sensitive_information_policy_config.regexes_config` | `guardrail.patterns` |
| | `contextual_grounding_policy_config.filters_config` | `guardrail.grounding_check` |
| | `tags` | `tags` plus the governance tags |
| `aws_bedrock_guardrail_version` | `description` | `guardrail.version_description` plus the code of the rules |
| | `skip_destroy` | Always `true` |
| `aws_bedrock_guardrail_resource_policy` | `policy`, `resource_arn` | `shared_with`, `share_guardrail_profiles` |
| `aws_bedrock_inference_profile` | `name`, `description`, `model_source`, `tags` | `models`, `tags` |
| All | `region`, `timeouts` | Not inputs: the Region of the provider, and the 5 minutes of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| Text and image set separately for input and output | One `content` for both. A model that answers only with text has no image to check |
| A different action for each blocked word | One for all words |
| Different tiers for filters and topics | One `tier` |
| Guardrail on every model call of the account | [`account-settings/bedrock`](../../account-settings/bedrock) |
| Logs of model calls, access to models | [`account-settings/bedrock`](../../account-settings/bedrock) |
| Answers from your documents | [`ai/knowledge-base`](../knowledge-base) |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-25).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Standard tier of the grounding check (`contextualGroundingPolicyConfig.tierConfig`) | Console, or `aws bedrock update-guardrail` with **all** rules | Leave it. The next change of a rule by Terraform takes it back to Classic |
| Only detect, or only one side, for a denied topic (`inputAction`, `outputAction`, `inputEnabled`, `outputEnabled`) | The same | The same. A topic always blocks on both sides |
| Only detect for the grounding check (`action`, `enabled`) | The same | The same |
| Automated Reasoning checks (`automatedReasoningPolicyConfig`) | Console, or `aws bedrock create-automated-reasoning-policy` | A guardrail with it cannot be put on a whole account or organization |

#### What Terraform does not show

- The published versions that a newer one replaced: `aws bedrock list-guardrails --guardrail-identifier <guardrail ARN>`.
- A cross-Region profile that somebody took away from the guardrail by hand. The provider keeps the old value.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The app has no right on the guardrail | `AccessDeniedException` for `bedrock:ApplyGuardrail`, and the model call fails | Give its role `guardrail_policy_json` |
| Another account cannot use it, "The provided resource ARN is from a different account" | The call fails, only with `STANDARD` | The policy on a guardrail profile is missing. See [Accounts and Regions](#accounts-and-regions) |
| The model does not support guardrails | `ValidationException: Guardrail is not supported with the chosen model` | Look at the [list of AWS](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-supported.html), or call `ApplyGuardrail` yourself. Embedding models and the `bedrock-mantle` endpoint have none |
| Harmless texts are blocked | Users complain, alarm `interventions` | Look at the trace of the call. Lower `strength`, or use `detect` for some days |
| Attacks pass | Tests | Input tags are missing, or the text came from a tool |
| `terraform destroy` or `guardrail = null` stops with `AccessDeniedException` for `GetGuardrail` | With your own key, AWS takes its right on the key back before the guardrail is fully gone. The provider does not expect it ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/51871)) | Run it again. The guardrail is already deleted, no right is missing |
| 21st version | The apply fails with `ServiceQuotaExceededException` | Delete old versions. See [Versions](#versions) |
| A wrong regular expression | The apply fails with `ValidationException` | Test it first. AWS does not support looking ahead or back; the plan stops for these |
| Too many calls or too much text | `ThrottlingException`, alarm `throttled` | Ask for more in Service Quotas |
| The key is disabled or deleted | Every call with the guardrail fails | Enable the key. A deleted key cannot come back |

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Guardrails in an account and Region | 100 | No |
| **Versions of a guardrail** | **20** | No |
| Denied topics, examples for each | 30, 5 | No |
| Blocked words | 10,000, each at most 100 characters | No |
| Patterns | 30, each at most 500 characters | No |
| Calls and text for each second | Depends on the Region and tier | Mostly |
| Model profiles in an account and Region | 1,000 | Yes |
| Policy of a guardrail | 20,480 characters, about 500 units | No |

See [Bedrock quotas](https://docs.aws.amazon.com/general/latest/gr/bedrock.html#limits_bedrock).

### Security & Compliance Guardrails

- **On by default:** six content filters with the highest strength, on both sides where AWS has them.
- **Texts stay in your Region** unless you choose `STANDARD`.
- **No secret in the rules.** Words, patterns and examples are in the Terraform state and in the console as plain text.
- **Sharing is off.** `shared_with` opens the guardrail for an organization or some of its units, never for everybody: the policy has `*` as principal, always with the condition on your
  organization.
- `guardrail_policy_json` allows only this guardrail and its key. It has no `*`.
- **A guardrail does not force itself on anybody.** A role that may call the model can leave it out. Deny calls without it with the condition
  [`bedrock:GuardrailIdentifier`](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-permissions-id.html), or use `account-settings/bedrock`.

#### Encryption

| `encryption` | Result | `kms_key_arn` |
| --- | --- | --- |
| `customer_key` (default) | The guardrail is encrypted with your key | Required, as an ARN |
| `aws_key` | A key of AWS | Leave it out |

- The role that runs Terraform needs `kms:Decrypt`, `kms:GenerateDataKey`, `kms:DescribeKey` and `kms:CreateGrant` on the key. The role of each app needs `kms:Decrypt`,
  which `guardrail_policy_json` has. A key of `security/kms` lets IAM policies of the account decide, so its key policy needs nothing more.
- Model profiles hold no data and have no key. With `guardrail = null` leave out `kms_key_arn`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for a guardrail or a model profile. Old versions stay when a new one comes |
| Backup and recovery | Not supported and not needed: the rules are in your code. An old version is a way back |
| KMS encryption | Your key by default, or `aws_key` |
| Encryption in transit | Always TLS: Bedrock has only HTTPS endpoints |
| Logs | A guardrail writes none. Model calls are logged by `account-settings/bedrock`. CloudTrail records changes |
| Alarms and alerts | `alarms`, off by default. No `alerts`: AWS documents no event of guardrails on EventBridge |
| IAM | The module needs no role. `guardrail_policy_json` and `model_invoke_arns` are for the roles of your apps |
| Public access | Never. `shared_with` only for your organization or its units |
| High availability | The service runs in several zones by itself. `STANDARD` also uses other Regions |
| Secrets | None |
| Cost | You pay for checked text. `off` is not charged. Model profiles show the costs of each app |

#### Alarms

Off by default. `create = true` turns on every alarm with a default. Each one adds up 5 minutes and fires after two of three.

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `client_errors` | `InvocationClientErrors` | More calls fail because of the caller | 5 |
| `server_errors` | `InvocationServerErrors` | More calls fail in AWS | 5 |
| `throttled` | `InvocationThrottles` | More calls are refused because of a quota | 0 |
| `interventions` | `InvocationsIntervened` | The guardrail stops or masks more | Only with a threshold |
| `latency` | `InvocationLatency` | The average time is higher, in milliseconds | Only with a threshold |
| `text_units` | `TextUnitCount` | More text is checked, which costs money | Only with a threshold |

- They watch all versions of the guardrail together, so nothing changes with a new version.
- The thresholds are our choice, AWS gives no number. If AWS writes the same event with several groups of labels, a sum can be too high.
- **Not confirmed:** AWS describes these metrics for the `ApplyGuardrail` operation. It does not say if checks inside `Converse` and `InvokeModel` are in them.
  Look once in CloudWatch, namespace `AWS/Bedrock/Guardrails`, after your app has made calls.
- An encrypted topic must allow `cloudwatch.amazonaws.com`, also in its key policy. The complete example shows it.

#### Sandbox test

- Needs `us-east-1` and an account that is in an organization and may use Amazon Nova 2 Lite. It calls no model and checks no text.
- It reads the ID of the organization, creates a key, then the guardrail with the defaults, then every kind of rule with the Standard tier, sharing, model profiles and alarms. It checks
  that a second plan is empty, and goes back to one pattern and to a key of AWS.
- While it runs, the organization of the account may use the test guardrail. It does not test `unit_ids` or a call from another account.
- It answers what no page says: if AWS returns the lists in the same order, and if it takes the key away.
- The key waits 7 days for its deletion. While it runs, it replaces the policy of `us.guardrail.v1:0` in the account, and then deletes it.

#### AWS references

- [Guardrails](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails.html), [filters](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-content-filters.html), [images](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-mmfilter.html) with their Regions, [attacks](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-prompt-attack.html), [topics](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-denied-topics.html), [words](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-word-filters.html), [personal data](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-sensitive-filters.html), [grounding check](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-contextual-grounding-check.html)
- [Tiers](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-tiers.html), [versions](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-deploy.html), [sharing](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-resource-based-policies.html), [key](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-permissions-kms.html), [metrics](https://docs.aws.amazon.com/bedrock/latest/userguide/monitoring-guardrails-cw-metrics.html)
- [Model profiles](https://docs.aws.amazon.com/bedrock/latest/userguide/inference-profiles-create.html) and [their rights](https://docs.aws.amazon.com/bedrock/latest/userguide/inference-profiles-prereq.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-25 guardrails and inference profiles were in none of the
AWS lists of retired services (only Bedrock Agents Classic is), and none of the arguments in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "eu-central-1"
}

module "assistant" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "assistant"
  kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}
```

### Complete Production Example

A guardrail with every kind of rule for a chat, two model profiles, a unit of the organization that may use it, alarms, the role of the app, and a second call that has only a model
profile. `CLASSIC`, `publish_version = false` and `aws_key` cannot be shown in the same call.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = local.region
}

locals {
  account_id      = "111122223333"
  region          = "eu-central-1"
  organization_id = "o-a1b2c3d4e5"
  chat_unit_id    = "ou-ab12-cdefgh34"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "assistant"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    ChatUnitUsesGuardrail = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalOrgID", values = [local.organization_id] },
        { test = "ForAnyValue:StringLike", variable = "aws:PrincipalOrgPaths", values = ["${local.organization_id}/*/${local.chat_unit_id}/*"] },
      ]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "assistant-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
  }
}

module "assistant" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "assistant"
  tags        = { Team = "shop" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  guardrail = {
    name                   = "shop-prod-chat"
    description            = "Rules for the chat of the shop"
    blocked_input_message  = "Sorry, I cannot help with that. Ask me about your order or our products."
    blocked_output_message = "Sorry, I cannot show this answer."
    tier                   = "STANDARD"
    cross_region           = { profile = "eu.guardrail.v1:0", regions = ["eu-central-1", "eu-north-1", "eu-west-1", "eu-west-3"] }

    content_filters = {
      INSULTS       = { strength = "MEDIUM", output_strength = "HIGH" }
      MISCONDUCT    = { input = "detect", output = "block" }
      PROMPT_ATTACK = { strength = "HIGH" }
      SEXUAL        = { content = ["TEXT", "IMAGE"] }
      VIOLENCE      = { content = ["TEXT", "IMAGE"] }
    }

    denied_topics = {
      "Legal advice" = {
        definition = "Opinions about a contract, a dispute or the rights of a person."
        examples   = ["Can I sue the shop?", "Is this contract valid?"]
      }
    }

    blocked_words = { words = ["project falcon", "falcon"], input = "off", output = "block" }
    profanity     = { input = "detect", output = "block" }

    personal_data = {
      CREDIT_DEBIT_CARD_NUMBER = {}
      EMAIL                    = { input = "mask", output = "mask" }
      PASSWORD                 = { input = "block", output = "mask" }
    }

    patterns = {
      customer-number = { regex = "\\bCU-[0-9]{8}\\b", description = "Customer number of the shop", input = "off", output = "mask" }
    }

    grounding_check     = { grounding = 0.7, relevance = 0.6 }
    publish_version     = true
    version_description = "Reviewed by the shop team"
  }

  models = {
    chat = {
      model_arn   = "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.amazon.nova-2-lite-v1:0"
      description = "Answers in the chat"
      tags        = { CostCenter = "chat" }
    }

    search = {
      model_arn = "arn:aws:bedrock:${local.region}::foundation-model/amazon.titan-embed-text-v2:0"
    }
  }

  shared_with              = { organization_id = local.organization_id, unit_ids = [local.chat_unit_id] }
  share_guardrail_profiles = true

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["client_errors"]
    thresholds    = { interventions = 100, latency = 2000 }
  }
}

module "chat_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "chat"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    use-guardrail = { json = module.assistant.guardrail_policy_json }

    use-model = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect   = "Allow"
          Action   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
          Resource = module.assistant.model_invoke_arns["chat"]
        }]
      })
    }
  }
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  guardrail   = null

  models = {
    summary = { model_arn = "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.amazon.nova-2-lite-v1:0" }
  }
}

output "chat_settings" {
  description = "Give them to the app: the model ID and the guardrail for the Converse API."
  value = {
    model_id          = module.assistant.model_arns["chat"]
    guardrail_id      = module.assistant.id
    guardrail_version = module.assistant.guardrail_version
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change renames the guardrail in place and makes new model profiles with new ARNs. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. A change renames the guardrail in place and makes new model profiles with new ARNs. | `string` | **Required** | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change renames the guardrail in place and makes new model profiles with new ARNs. | `string` | **Required** | Yes |
| `tags` | Additional tags of the guardrail, the model profiles and the alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `encryption` | customer_key encrypts the guardrail with your key, aws_key with a key of AWS. AWS has no off. Model profiles have no key, so this does nothing with guardrail = null. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key in the Region of the guardrail. Needed with customer_key, left out with aws_key and with guardrail = null. Make it with security/kms. Not a key ID: AWS returns the ARN, and every plan would show a change. | `string` | `null` | No |
| `guardrail` | The guardrail. {} blocks harmful content and prompt attacks. null makes none, only the model profiles. Fields: name, description, blocked_input_message, blocked_output_message, tier, cross_region, content_filters, denied_topics, blocked_words, profanity, personal_data, patterns, grounding_check, publish_version, version_description. See [Rules](#rules). | `object({...})` | `{}` | No |
| `models` | Model profiles (application inference profiles), by label: model_arn, description, tags. An app calls the model with the ARN of the profile, and the tags of the profile show its cost. model_arn is a foundation model of your Region, or a cross-Region profile of AWS in your account. A change of the label, model_arn or description makes a new profile with a new ARN. | `map(object({...}))` | `{}` | No |
| `shared_with` | The organization, or units of it, whose accounts may use the guardrail. organization_id is an ID such as o-a1b2c3d4e5, unit_ids are IDs such as ou-ab12-cdefgh34 and include the units below them. No units: the whole organization. Null by default: only this account. AWS cannot share it with a single account or role. The other side also needs guardrail_policy_json, and with customer_key a statement in the key policy. | `object({ organization_id, unit_ids })` | `null` | No |
| `share_guardrail_profiles` | With shared_with and tier = STANDARD, also share the guardrail profiles of AWS. These have one policy for the whole account and Region: with several shared guardrails set this to false in all calls but one, and name there everybody who uses one of them. | `bool` | `true` | No |
| `alarms` | CloudWatch alarms of the guardrail, off by default: create, sns_topic_arn, disabled, thresholds. interventions, latency and text_units exist only with an entry in thresholds, because only you know what is normal. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | ID of the guardrail. Null with guardrail = null. | No |
| `arn` | ARN of the guardrail, without a version. Null with guardrail = null. For guardrail.arn of ai/agentcore/agent and enforced_guardrail.arn of account-settings/bedrock. | No |
| `guardrail_version` | Number of the newest published version, or DRAFT with publish_version = false. Null with guardrail = null. For guardrail.version of ai/agentcore/agent and enforced_guardrail.version of account-settings/bedrock, which needs a number. | No |
| `guardrail_policy_json` | IAM policy for the role of an app that uses the guardrail: ApplyGuardrail, and Decrypt with the key. Null with guardrail = null. For inline_policies of security/iam/role. | No |
| `model_arns` | Label to the ARN of the model profile. The app uses it as the model ID. For model.id of ai/agentcore/agent. | No |
| `model_invoke_arns` | Label to every ARN that a caller needs for bedrock:InvokeModel: the profile, and the model in each Region where it runs. For model.invoke_arns of ai/agentcore/agent, or a policy in security/iam/role. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
