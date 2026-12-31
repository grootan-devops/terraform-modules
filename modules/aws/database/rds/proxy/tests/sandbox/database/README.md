# Sandbox helper: database

A test helper, not a module for callers. The sandbox test of the proxy (`tests/sandbox/integration.tftest.hcl`) calls it to get an
Aurora PostgreSQL cluster with a writer and a reader, and a secret with the user `app`. The password is made while Terraform runs and is
never in the state.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.

The scanner `trivy` reports that the cluster has no key of yours (`AWS-0079`), no deletion protection (`AWS-0343`) and no Performance Insights
(`AWS-0133`). The code skips these three: the cluster lives for some minutes, is empty, and the test must delete it.
