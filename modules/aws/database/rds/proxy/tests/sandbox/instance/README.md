# Sandbox helper: instance

A test helper, not a module for callers. The sandbox test of the proxy (`tests/sandbox/integration.tftest.hcl`) calls it to get a small RDS instance with
MariaDB or SQL Server Express, and a secret with the user `app`. The password is made while Terraform runs and is never in the state.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.

The code skips the findings of the scanner `trivy` about backups, encryption, deletion protection, IAM login and Performance Insights: the instance lives for some
minutes, is empty, and the test must delete it.
