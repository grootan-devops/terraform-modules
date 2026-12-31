terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "subnet_id" {
  description = "Private subnet of the sandbox VPC for the instance."
  type        = string
  nullable    = false
}

data "aws_ssm_parameter" "ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_instance" "this" {
  ami           = data.aws_ssm_parameter.ami.insecure_value
  instance_type = "m6i.large"
  subnet_id     = var.subnet_id

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }

  tags = {
    Name = "mirror-sbx-source"
  }
}

output "instance_id" {
  description = "Instance ID, for source_instance."
  value       = aws_instance.this.id
}

output "network_interface_id" {
  description = "Primary network interface of the instance, a mirror source or target."
  value       = aws_instance.this.primary_network_interface_id
}
