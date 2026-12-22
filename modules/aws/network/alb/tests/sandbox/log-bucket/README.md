# Sandbox helper: log-bucket

A test helper, not a module for callers. The ALB sandbox test
(`tests/sandbox/integration.tftest.hcl`) calls it twice:

- run `log_bucket` creates a caller-owned log bucket with SSE-S3 (`AES256`) default encryption,
  a public access block, `BucketOwnerEnforced` ownership and the bucket policy taken from the ALB
  module's `access_logs_bucket_policy_statement_json` output;
- run `access_log_test_file` applies it again with `check_test_file = true`, which reads
  `<bucket>/<prefix>/AWSLogs/<account>/ELBAccessLogTestFile`, the file Elastic Load Balancing
  writes when it enables access logging
  ([access logs](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html)).

The bucket has `force_destroy = true` so the sandbox teardown can delete it with the test file
inside. ALB logs do not support SSE-KMS, so this bucket does not follow the KMS rule; that is the
open owner decision O2 in the ALB README.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
