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
- Validate contracts at plan time. A target that is not in the stack's VPC, or a key that is
  disabled, fails with a clear message before apply.

### 8.3 Security

- Encryption at rest with a KMS key (section 3.3) and in transit with TLS. Set the minimum TLS
  version where the service allows it.
- Least-privilege IAM generated from the contracts. No `*` unless the AWS API requires it, and the
  README names each exception.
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
