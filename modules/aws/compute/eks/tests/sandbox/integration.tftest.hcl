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

run "setup_surroundings" {
  state_key = "surroundings"

  module {
    source = "./tests/sandbox/surroundings"
  }

  variables {
    zone = "us-east-1a"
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
    api                 = { from_prefix_lists = { pipeline = run.setup_surroundings.prefix_list_id } }
    control_plane       = { own_egress = true }
    addons              = { metrics_server = { namespace = "metrics", preserve = true } }
    apps                = { reader = { namespace = "default", service_account = "reader", managed_policy_arns = ["arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly"], session_tags = false } }

    node_groups = {
      main = {
        instance_types  = ["t4g.medium"]
        min_size        = 2
        max_size        = 3
        cpu_credits     = "standard"
        placement       = { group_name = run.setup_surroundings.placement_group_name }
        update_count    = 1
        update_strategy = "MINIMAL"

        repair_settings = {
          parallel_count     = 1
          stop_above_percent = 50
          rules              = [{ condition = "NetworkingReady", reason = "IPAMDNotRunning", wait_minutes = 10, action = "Reboot" }]
        }
      }

      reserved = {
        instance_types       = ["t4g.medium"]
        subnet_ids           = [run.setup_vpc.subnet_ids["private"][0]]
        min_size             = 1
        max_size             = 1
        capacity_reservation = { id = run.setup_surroundings.capacity_reservation_id }
        repair_settings      = { parallel_percent = 50, stop_above_count = 1 }
      }

      virtual = {
        instance_types = ["c8i.large"]
        min_size       = 1
        max_size       = 1
        cpu            = { cores = 1, threads_per_core = 1, nested_virtualization = true }
      }
    }
  }

  assert {
    condition     = aws_eks_cluster.this.status == "ACTIVE" && alltrue([for group in aws_eks_node_group.this : group.status == "ACTIVE"])
    error_message = "The cluster and its nodes must run."
  }

  assert {
    condition     = length(output.autoscaling_group_names) == 3 && output.autoscaling_group_names["main"] != null
    error_message = "Each node group must have an Auto Scaling group."
  }

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].control_plane_egress_mode == "CUSTOMER_ROUTED" && startswith(aws_vpc_security_group_ingress_rule.api_prefix_list["pipeline"].security_group_rule_id, "sgr-")
    error_message = "The control plane must use the subnets, and the prefix list must be in a rule."
  }

  assert {
    condition     = aws_eks_addon.main["metrics_server"].namespace_config[0].namespace == "metrics" && aws_eks_pod_identity_association.app["reader"].disable_session_tags
    error_message = "The add-on must be in its own namespace, and the app must send no session tags."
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
    api                 = { from_prefix_lists = { pipeline = run.setup_surroundings.prefix_list_id } }
    control_plane       = { own_egress = true }
    addons              = { metrics_server = { namespace = "metrics", preserve = true } }
    apps                = { reader = { namespace = "default", service_account = "reader", managed_policy_arns = ["arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly"], session_tags = false } }

    node_groups = {
      main = {
        instance_types  = ["t4g.medium"]
        min_size        = 2
        max_size        = 3
        cpu_credits     = "standard"
        placement       = { group_name = run.setup_surroundings.placement_group_name }
        update_count    = 1
        update_strategy = "MINIMAL"

        repair_settings = {
          parallel_count     = 1
          stop_above_percent = 50
          rules              = [{ condition = "NetworkingReady", reason = "IPAMDNotRunning", wait_minutes = 10, action = "Reboot" }]
        }
      }

      reserved = {
        instance_types       = ["t4g.medium"]
        subnet_ids           = [run.setup_vpc.subnet_ids["private"][0]]
        min_size             = 1
        max_size             = 1
        capacity_reservation = { id = run.setup_surroundings.capacity_reservation_id }
        repair_settings      = { parallel_percent = 50, stop_above_count = 1 }
      }

      virtual = {
        instance_types = ["c8i.large"]
        min_size       = 1
        max_size       = 1
        cpu            = { cores = 1, threads_per_core = 1, nested_virtualization = true }
      }
    }
  }

  assert {
    condition     = aws_eks_cluster.this.arn == run.cluster.arn
    error_message = "A second plan must keep the cluster."
  }
}
