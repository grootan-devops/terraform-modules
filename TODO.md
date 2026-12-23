# TODO

Only open work. What is built is in the README of each module, in the table "Baseline features".

## Needs a sandbox run first

- [ ] Run the sandbox test of every module marked "New" once in a test account, before the first release. None has run in AWS yet
- [ ] `website-monitoring`: AWS creates the log group of a canary with a random name, without our key and end date. Set 3 days by hand after
  the first apply, see its README
- [ ] `network-monitoring`: confirm that Internet Monitor uses the log groups that the module creates first
- [ ] `network-monitoring`: AWS does not document the dimensions of the probe metrics. Confirm `Monitor`
- [ ] `resilience-hub`: confirm the parameters of `aws:memorydb:multi-region-cluster-pause-replication` (AWS writes `region` in one place and not
  in the other), then add it to `REGION_DISCONNECT`. Also try `aws:dsql:cluster-connection-failure`
- [ ] `network/vpc`: look if the alarms of a regional NAT gateway get data. They use the zone name, AWS does not say if it wants the zone ID
- [ ] `network/ipam`: look once at `PercentAvailable` and `SubnetIPUsage`: the default thresholds are 20 (percent) and 0.8 (share)
- [ ] `network/vpc-lattice`: look if the alarms get data. They use the ID of the service and target group, not the name
- [ ] `network/vpn`: check that `tunnel1` of the secret is Tunnel 1 in AWS, and that a new key for one tunnel leaves the other alone. Try Cloud
  WAN and the concentrator, which CloudFormation allows but describes only in its schema
- [ ] `storage/s3/standard`: try the logs of Global Accelerator, `min_tls_version = "1.3"` with log services, and a copy to another account
- [ ] `storage/s3/table`: try a copy to another Region in two applies, and `force_destroy` with copied tables
- [ ] `account-settings/s3`: try the Lake Formation role, and the message when somebody changes the account block
- [ ] `security/secrets-manager`: look if the messages of a failed rotation and a failed copy arrive (the field `additionalEventData.SecretId` is a
  guess), if AWS takes a rotation on an empty secret, and `*` with `aws:PrincipalOrgID`
- [ ] `security/cognito`: try the secret of Google in the stack, MFA by email without a phone number as the second way to recover, a second plan
  with SAML, and look if alerts and alarms get data

## Wait for the Terraform provider

Check again after an upgrade. Not possible in 6.75.0:

- [ ] `resilience-hub`: reports in S3. Without them old assessments are lost when a service is replaced
- [ ] `network/client-vpn`: certificate revocation lists, and accepting an endpoint on a transit gateway of another account
- [ ] `account-settings/ec2`: force IMDSv2 for all instances, not only as the default
- [ ] `storage/s3/table`: metrics and alarm of a failed copy, access logs, storage class
- [ ] `security/secrets-manager`: a copy of a secret in another account
- [ ] `storage/s3/vector`: access logs, and full-text search
- [ ] `security/cognito`: your own KMS key for the users, a copy in another Region, passkeys with required MFA, SMS through End User Messaging,
  and TLS 1.3 only on your own domain

## To decide

- [ ] `amplify`: stay on Amplify Hosting, or move to the new Amplify (Gen 3)? It is possible with Cloud Control, as in `security-hub`, but a static
  site cannot set security headers there
