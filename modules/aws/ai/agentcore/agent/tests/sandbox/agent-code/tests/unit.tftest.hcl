mock_provider "aws" {}

variables {
  bucket = "agent-sbx-dev-code"
}

run "code" {
  command = apply

  assert {
    condition     = output.key == "agent.zip" && aws_s3_object.code.bucket == "agent-sbx-dev-code" && startswith(aws_s3_object.code.content_base64, "UEsD")
    error_message = "The helper must put a zip into the bucket."
  }
}
