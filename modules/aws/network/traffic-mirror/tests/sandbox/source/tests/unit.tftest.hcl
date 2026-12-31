mock_provider "aws" {
  mock_data "aws_ssm_parameter" {
    defaults = { insecure_value = "ami-0123456789abcdef0" }
  }
}

variables {
  subnet_id = "subnet-0123456789abcdef0"
}

run "instance" {
  command = plan

  assert {
    condition     = aws_instance.this.instance_type == "m6i.large" && aws_instance.this.subnet_id == "subnet-0123456789abcdef0" && aws_instance.this.ami == "ami-0123456789abcdef0"
    error_message = "The helper creates one instance of a type that can be a mirror source."
  }
}
