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

  default_tags {
    tags = {
      CostCentre = "platform"
    }
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed key built with security/kms, with the key policy statements listed in the module README."
  type        = string
  default     = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
}

variable "dr_vault_arn" {
  description = "Backup vault in another Region that receives a copy of each cluster recovery point."
  type        = string
  default     = "arn:aws:backup:us-west-2:111122223333:backup-vault:shop-prod-core-dr"
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarm and OK notifications."
  type        = string
  default     = "arn:aws:sns:us-east-1:111122223333:platform-alerts"
}

module "eks_cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks/cluster?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "core"
  kms_key_arn = var.kms_key_arn
  tags        = { Owner = "platform-team" }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  kubernetes = {
    version           = "1.33"
    ip_family         = "ipv4"
    service_ipv4_cidr = "172.20.0.0/16"
  }

  network = {
    vpc_id             = "vpc-0123456789abcdef0"
    subnet_ids         = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb", "subnet-0cccccccccccccccc"]
    security_group_ids = ["sg-0aaaaaaaaaaaaaaaa"]
  }

  security_group = {
    create = true
    api_ingress = {
      vpn     = { cidr_ipv4 = "10.50.0.0/16", description = "Corporate VPN" }
      bastion = { security_group_id = "sg-0bbbbbbbbbbbbbbbb", description = "Bastion hosts" }
    }
  }

  endpoint = {
    private_access      = true
    public_access       = true
    public_access_cidrs = ["203.0.113.0/24"]
  }

  access = {
    bootstrap_cluster_creator_admin = false
    entries = {
      platform_admin = {
        principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
        user_name     = "platform-admin:{{SessionName}}"
        policies = {
          cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" }
        }
      }
      team_a = {
        principal_arn     = "arn:aws:iam::111122223333:role/team-a"
        kubernetes_groups = ["team-a"]
        policies = {
          edit = {
            policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
            scope_type = "namespace"
            namespaces = ["team-a"]
          }
        }
        tags = { Team = "team-a" }
      }
      self_managed_nodes = {
        principal_arn = "arn:aws:iam::111122223333:role/self-managed-nodes"
        type          = "EC2_LINUX"
      }
    }
  }

  logging = {
    types             = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
    retention_in_days = 365
  }

  control_plane = {
    event_ttl                   = "1h"
    terminated_pod_gc_threshold = 1000
    service_node_port_range     = { min_port = 30000, max_port = 32767 }
  }

  ha = {
    zonal_shift = true
  }

  protection = {
    deletion_protection = true
  }

  backup = {
    retention_days    = 35
    copy_to_vault_arn = var.dr_vault_arn
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    disabled      = ["scheduler_errors"]
    thresholds    = { apiserver_throttled_429 = 50 }
  }
}

output "cluster" {
  value = {
    name                      = module.eks_cluster.name
    arn                       = module.eks_cluster.arn
    endpoint                  = module.eks_cluster.endpoint
    oidc_issuer_url           = module.eks_cluster.oidc_issuer_url
    cluster_security_group_id = module.eks_cluster.cluster_security_group_id
    log_group_arn             = module.eks_cluster.log_group_arn
    backup_plan_arn           = module.eks_cluster.backup_plan_arn
    backup_vault_arn          = module.eks_cluster.backup_vault_arn
    alarm_arns                = module.eks_cluster.alarm_arns
  }
}
