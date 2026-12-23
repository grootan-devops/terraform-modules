# TODO

Only open work. What is built is in the README of each module, in the table "Baseline features".

## Needs a sandbox run first

- [ ] `website-monitoring` and `network-monitoring`: AWS creates the log groups `/aws/lambda/cwsyn-<canary>-<id>`, the copy of real-user data,
  and `/aws/internet-monitor/<name>/...`, without our key and end date. Find out the exact names, then see if Terraform can create them first
- [ ] `network-monitoring`: AWS does not document the dimensions of the probe metrics. Confirm `Monitor`
- [ ] `resilience-hub`: confirm the parameters of `aws:memorydb:multi-region-cluster-pause-replication` (AWS writes `region` in one place and not
  in the other), then add it to `REGION_DISCONNECT`. Also try `aws:dsql:cluster-connection-failure`

## Wait for the Terraform provider

Check again after an upgrade. Not possible in 6.75.0:

- [ ] `resilience-hub`: reports in S3. Without them old assessments are lost when a service is replaced

## To decide

- [ ] `amplify`: stay on Amplify Hosting, or move to the new Amplify (Gen 3)? It is possible with Cloud Control, as in `security-hub`, but a static
  site cannot set security headers there
