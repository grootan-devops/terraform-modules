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
  description = "Zone of the reserved server."
  type        = string
  nullable    = false
}

resource "aws_ec2_managed_prefix_list" "this" {
  name           = "eks-sbx-pipeline"
  address_family = "IPv4"
  max_entries    = 1

  entry {
    cidr        = "10.94.0.0/24"
    description = "Public subnet of the sandbox VPC"
  }
}

resource "aws_placement_group" "this" {
  name     = "eks-sbx-spread"
  strategy = "spread"
}

resource "aws_ec2_capacity_reservation" "this" {
  availability_zone       = var.zone
  instance_type           = "t4g.medium"
  instance_platform       = "Linux/UNIX"
  instance_count          = 1
  instance_match_criteria = "targeted"

  tags = {
    Name = "eks-sbx-reserved"
  }
}

output "prefix_list_id" {
  description = "Prefix list with one range, for api.from_prefix_lists."
  type        = string
  value       = aws_ec2_managed_prefix_list.this.id
}

output "placement_group_name" {
  description = "Placement group of the strategy spread, for placement.group_name."
  type        = string
  value       = aws_placement_group.this.name
}

output "capacity_reservation_id" {
  description = "Room for one t4g.medium, for capacity_reservation.id."
  type        = string
  value       = aws_ec2_capacity_reservation.this.id
}
