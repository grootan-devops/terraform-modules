mock_provider "aws" {}

variables {
  zone = "us-east-1a"
}

run "snapshot" {
  command = plan

  assert {
    condition     = aws_ebs_volume.this.encrypted && aws_ebs_volume.this.size == 1 && aws_ebs_volume.this.availability_zone == "us-east-1a"
    error_message = "The helper makes the smallest disk, encrypted, in the given zone."
  }
}
