## 9. Design considerations for every module

Work through each heading below before writing HCL. Record the answer in the module README.

### 8.1 Resources and dependent resources

- List the primary resource and every dependent resource the service needs to work. A WAF web ACL
  depends on rule groups, IP sets, a logging configuration and an association to the protected
  resource. The module owns the ones that have no life outside it, and takes the rest as inputs.
- Separate **owned** resources (created and destroyed with the module) from **referenced** resources
  (ARNs or IDs passed in). A rule group shared by several web ACLs is referenced, not owned.
- Use separate resources for attachments and policies where the provider recommends them, so
  drift detection works (see the SQS example in 8a.1).

### 8.2 Inputs and outputs (integration)

- Inputs are typed contracts. Where a contract is a bare ARN, such as `producers` or
  `event_sources` as maps of ARNs, each ARN is validated by pattern and the module derives its type
  from it. Loose, unvalidated ARN variables are not allowed: `targets`, `event_sources`,
  `producers`, `certificate_arn`, `security_group_ids` and `subnet_ids` are validated before use.
- Each contract drives the least-privilege IAM or resource policy the module writes. The caller
  does not hand-write those.
- Outputs follow section 4. Downstream modules read the outputs, so an output a consumer needs is a
  contract, and changing it is a breaking change.
- Validate contracts at plan time (section 8.9). A target that is not in the stack's VPC, or a key
  that is disabled, fails with a clear message before apply.

### 8.3 Security

- Encryption at rest per section 3.3. Encryption in transit with TLS; set the minimum TLS version
  where the service allows it.
- IAM per section 3.4, generated from the contracts (section 8.2).
- Logging on by default where the service has it: WAF logs, ALB access logs, CloudTrail data events
  where relevant. Log destinations are inputs, and the module does not own a bucket it does not
  need.
- Public exposure is an explicit opt-in input, never a default. Default-deny on security groups and
  public access blocks on storage.
- Check the AWS security best practices page for the service and record the URL in the README.

### 8.4 High availability

- Use the HA setting that the service offers, through the caller's `ha` input (section 2): multi-AZ subnets,
  multi-AZ replicas, or multiple tasks across AZs.
- Note the services that are regional by design and have no AZ setting. For those, the HA control is
  the failover or recovery path, not a flag.
- Health checks and their thresholds are inputs with defaults that match the service's own guidance.

### 8.5 Backup and recovery

- Native recovery first (PITR, automated backups, versioning). AWS Backup only where the service has
  no native option.
- Retention is a caller input with a stated default (section 3.2). Vault lock is an option where the caller needs it. Services AWS Backup does not
  support are exempt (section 3.2).
- Restore is tested. The module README names the restore procedure, and the team schedules a
  restore test.

### 8.6 Resilience

- Retries and timeouts are configured on the caller side where the service needs them. The module
  sets sane defaults, such as the SQS redrive count in 8a.1.
- Failure modes are documented per resource: what fails, what the module alarms on, and what the
  operator does.
- Quotas and limits that a dev could hit are listed in the README, with the AWS quota page URL.

### 8.7 Official AWS reference

For each design decision, record the AWS documentation page it came from. Use the service's
developer guide, its security best practices page, its quota page, and the Well-Architected pillar
that applies (security, reliability, cost). A decision without a recorded source is not finished.

### 8.8 File layout

This is the one place the module file layout is written. Other docs, the plan and the module agents
point here.

- **Fixed files**, in every module that has content for them:
  - `versions.tf`: the `terraform` block, `required_providers` and provider configuration aliases.
  - `variables.tf`: every `variable` block.
  - `outputs.tf`: every `output` block.
  - `data.tf`: every `data` source, including the inline key check in a service module that takes
    `kms_key_arn`: the `data "aws_kms_key"` with its postconditions and the
    `data "aws_caller_identity"` it compares against (section 3.3).
  - `locals.tf`: every `locals` block, including derived names, tags, and policy JSON built from
    locals.
  - `<resource_name>.tf`: the module's primary resource or resources of its one resource family,
    in a file named after that family, short and lowercase: for example `kms.tf` (the
    `aws_kms_key` and its alias) in `security/kms`, `sqs.tf` (the queue) in an SQS module,
    `alarm.tf` in an alarm module.
- **No `main.tf`.** Modules do not use `main.tf`; the primary resource file is always named after
  the resource family.
- **Other resources** in the family each go in their own file named by concern, short and lowercase:
  for example `replica.tf`, `alarms.tf`, `iam.tf`, `dlq.tf`, `log_group.tf`.
- **No empty files and no comment-only files.** A file exists only when it has content. No `.tf`
  file holds only comments.
- **No file maps.** No module file carries a comment-only file map or a header comment that
  describes other files. Comments explain behaviour in the file they sit in.
- Examples (`examples/<name>/main.tf`) and tests (`tests/*.tftest.hcl`) keep their own layout.

### 8.9 Plan-time validation

This is the one place the plan-time validation rule is written. Other docs, the plan and the module
agents point here.

- A module catches every known-invalid input at plan time with a clear message. It does not leave
  an input for the provider or AWS to reject at apply.
- Where an AWS or provider rule depends on the combination of two or more inputs (for example
  `key_usage` with `key_spec`, or a feature that needs a particular type), the module checks the
  combination with a cross-variable `validation` block (Terraform >= 1.9).
- The allowed combinations for each type are written once, with their AWS source, in the standard
  section that owns that type (for KMS, the key usage and key spec table in section 3.3). The
  module's `variables.tf` matches that table.
- The error message names the input values given and the allowed values.
- Account quotas (for example roles per account) are not checked at plan time. The module cannot read them
  without extra permissions, so they are listed in the README (section 8.6).
- Each validation has a negative test: a `run` block with `expect_failures` on the variable.
