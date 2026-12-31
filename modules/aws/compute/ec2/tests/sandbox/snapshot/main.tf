terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "zone" {
  description = "Zone of the disk that the snapshot is made of."
  type        = string
  nullable    = false
}

#trivy:ignore:AWS-0027
resource "aws_ebs_volume" "this" {
  availability_zone = var.zone
  encrypted         = true
  size              = 1
  type              = "gp3"

  tags = {
    Name = "ec2-sbx-snapshot"
  }
}

resource "aws_ebs_snapshot" "this" {
  volume_id = aws_ebs_volume.this.id

  tags = {
    Name = "ec2-sbx-snapshot"
  }
}

output "id" {
  description = "Snapshot of an empty disk of 1 GiB, for data_disks."
  type        = string
  value       = aws_ebs_snapshot.this.id
}
