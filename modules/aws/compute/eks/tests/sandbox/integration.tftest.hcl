provider "aws" {
  region = "us-east-1"
}

variables {
  application = "eks-sbx"
  environment = "dev"
  name        = "it"
}

run "setup_admin" {
  state_key = "admin"

  module {
    source = "../../security/iam/role"
  }

  variables {
    name             = "admin"
    trusted_services = ["ec2.amazonaws.com"]
  }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    cidr_block = "10.94.0.0/16"
    encryption = "aws_key"
    nat        = { mode = "single_zone", zone = "us-east-1a" }
    subnets = {
      public  = { type = "public", cidr_blocks = { us-east-1a = "10.94.0.0/24", us-east-1b = "10.94.1.0/24" } }
      private = { type = "private", cidr_blocks = { us-east-1a = "10.94.16.0/20", us-east-1b = "10.94.32.0/20" } }
    }
  }
}

run "cluster" {
  state_key = "cluster"

  variables {
    kubernetes_version  = "1.36"
    subnet_ids          = run.setup_vpc.subnet_ids["private"]
    encryption          = "aws_key"
    deletion_protection = false
    access              = { me = { principal_arn = run.setup_admin.arn, permissions = { cluster_admin = [] } } }
    node_groups         = { main = { instance_types = ["t4g.medium"], min_size = 2, max_size = 3 } }
    addons              = { metrics_server = {} }
  }

  assert {
    condition     = aws_eks_cluster.this.status == "ACTIVE" && alltrue([for group in aws_eks_node_group.this : group.status == "ACTIVE"])
    error_message = "The cluster and its nodes must run."
  }

  assert {
    condition     = length(output.autoscaling_group_names) == 1 && output.autoscaling_group_names["main"] != null
    error_message = "The node group must have an Auto Scaling group."
  }
}

run "cluster_again" {
  state_key = "cluster"
  command   = plan

  variables {
    kubernetes_version  = "1.36"
    subnet_ids          = run.setup_vpc.subnet_ids["private"]
    encryption          = "aws_key"
    deletion_protection = false
    access              = { me = { principal_arn = run.setup_admin.arn, permissions = { cluster_admin = [] } } }
    node_groups         = { main = { instance_types = ["t4g.medium"], min_size = 2, max_size = 3 } }
    addons              = { metrics_server = {} }
  }

  assert {
    condition     = aws_eks_cluster.this.arn == run.cluster.arn
    error_message = "A second plan must keep the cluster."
  }
}
