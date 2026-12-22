terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "node_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks/node_group?ref=<version>"

  application              = "shop"
  environment              = "prod"
  name                     = "general"
  cluster_name             = "shop-prod-core"
  kubernetes_version       = "1.33"
  kms_key_arn              = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  network = {
    subnet_ids = [
      "subnet-0aaaaaaaaaaaaaaaa",
      "subnet-0bbbbbbbbbbbbbbbb",
      "subnet-0cccccccccccccccc",
    ]
  }

  compute = {
    ami_type       = "AL2023_x86_64_STANDARD"
    capacity_type  = "ON_DEMAND"
    instance_types = ["m7i.large", "m6i.large"]
    labels         = { workload = "general" }
    taints = [
      { key = "dedicated", value = "general", effect = "NO_SCHEDULE" },
    ]
  }

  scaling = {
    min_size     = 3
    max_size     = 9
    desired_size = 3
  }

  update = {
    max_unavailable            = null
    max_unavailable_percentage = 20
  }

  storage = {
    root_volume_size = 100
    root_volume_type = "gp3"
  }

  metadata = {
    hop_limit = 2
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:platform-alerts"
    disabled      = []
  }

  tags = {
    Team = "platform"
  }
}

output "node_group_arn" {
  value = module.node_group.arn
}

output "role_arn" {
  value = module.node_group.role_arn
}
