mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/deployer"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_vpc" {
    defaults = {
      cidr_block              = "10.0.0.0/16"
      cidr_block_associations = [{ association_id = "vpc-cidr-assoc-0a1b2c3d4e5f60718", cidr_block = "10.0.0.0/16", state = "associated" }]
      enable_dns_support      = true
      enable_dns_hostnames    = true
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id                     = "vpc-0123456789abcdef0"
      available_ip_address_count = 250
      outpost_arn                = ""
      availability_zone_id       = "use1-az1"
    }
  }

  mock_data "aws_eks_cluster_versions" {
    defaults = {
      cluster_versions = [{ cluster_version = "1.33", version_status = "STANDARD_SUPPORT" }]
    }
  }

  mock_data "aws_eks_access_policies" {
    defaults = {
      access_policies = [
        { arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy", name = "AmazonEKSClusterAdminPolicy" },
        { arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminPolicy", name = "AmazonEKSAdminPolicy" },
        { arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy", name = "AmazonEKSEditPolicy" },
        { arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy", name = "AmazonEKSViewPolicy" },
      ]
    }
  }

  # Existing backup vault read by storage/backup when backup.vault = "existing".
  mock_data "aws_backup_vault" {
    defaults = {
      name        = "shared-eks"
      arn         = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-eks"
      kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
    }
  }

  # Known values for computed attributes that flow back into validated arguments on later runs.
  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/shop-dev-core-cluster"
    }
  }

  override_data {
    target = data.aws_subnet.this["subnet-0bbbbbbbbbbbbbbbb"]
    values = {
      vpc_id                     = "vpc-0123456789abcdef0"
      available_ip_address_count = 250
      outpost_arn                = ""
      availability_zone_id       = "use1-az2"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "core"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
  kubernetes = {
    version = "1.33"
  }
  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
  }
  access = {
    entries = {
      platform_admin = {
        principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
        policies = {
          cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" }
        }
      }
    }
  }
}

# B1: defaults and rendered name; fixed settings of the owner rule and the spec decisions.
run "defaults_and_rendered_name" {
  command = plan

  assert {
    condition     = aws_eks_cluster.this.name == "shop-dev-core"
    error_message = "The cluster name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_eks_cluster.this.version == "1.33"
    error_message = "The cluster version must come from kubernetes.version."
  }

  assert {
    condition     = aws_eks_cluster.this.deletion_protection == true
    error_message = "Deletion protection must default to true."
  }

  assert {
    condition     = aws_eks_cluster.this.access_config[0].authentication_mode == "API"
    error_message = "Authentication mode must be fixed to API."
  }

  assert {
    condition     = aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions == false
    error_message = "Creator admin must default to false."
  }

  assert {
    condition     = aws_eks_cluster.this.bootstrap_self_managed_addons == true
    error_message = "bootstrap_self_managed_addons must be fixed to true."
  }

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_private_access == true && aws_eks_cluster.this.vpc_config[0].endpoint_public_access == false
    error_message = "The endpoint must default to private only."
  }

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].control_plane_egress_mode == "AWS_MANAGED"
    error_message = "Control-plane egress mode must be fixed to AWS_MANAGED."
  }

  assert {
    condition     = aws_eks_cluster.this.upgrade_policy[0].support_type == "STANDARD"
    error_message = "Upgrade support type must be fixed to STANDARD (no extended support)."
  }

  assert {
    condition     = aws_eks_cluster.this.control_plane_scaling_config[0].tier == "standard"
    error_message = "Control-plane scaling tier must be fixed to standard (no provisioned tier)."
  }

  assert {
    condition     = aws_eks_cluster.this.zonal_shift_config[0].enabled == true
    error_message = "Zonal shift must default to true."
  }

  assert {
    condition     = aws_eks_cluster.this.enabled_cluster_log_types == toset(["api", "audit", "authenticator", "controllerManager", "scheduler"])
    error_message = "All five control-plane log types must be on by default."
  }

  assert {
    condition     = aws_eks_cluster.this.kubernetes_network_config[0].ip_family == "ipv4"
    error_message = "ip_family must default to ipv4."
  }

  assert {
    condition     = length(aws_eks_cluster.this.kube_api_server_config) == 0 && length(aws_eks_cluster.this.kube_controller_manager_config) == 0 && length(aws_eks_cluster.this.kube_scheduler_config) == 0
    error_message = "No control-plane component block may be sent by default."
  }

  assert {
    condition     = length(aws_security_group.this) == 1 && length(aws_vpc_security_group_ingress_rule.api) == 0
    error_message = "The module's security group must be created by default, with no ingress rules."
  }

  assert {
    condition     = aws_security_group.this[0].name == "shop-dev-core-control-plane" && aws_security_group.this[0].vpc_id == "vpc-0123456789abcdef0"
    error_message = "The security group must be named <rendered>-control-plane and sit in the cluster VPC."
  }

  assert {
    condition     = output.log_group_name == "/aws/eks/shop-dev-core/cluster"
    error_message = "The control-plane log group must be /aws/eks/<cluster>/cluster."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "The kms_key_arn output must equal the input key."
  }

  assert {
    condition     = toset(keys(output.access_entry_arns)) == toset(["platform_admin"])
    error_message = "access_entry_arns must be keyed by access entry key."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "Alarms must be off by default."
  }
}

# B2: caller tags reach every taggable resource.
run "caller_tags_kept" {
  command = plan

  variables {
    tags = { CostCentre = "42" }
  }

  assert {
    condition     = aws_eks_cluster.this.tags["CostCentre"] == "42" && aws_security_group.this[0].tags["CostCentre"] == "42" && aws_eks_access_entry.this["platform_admin"].tags["CostCentre"] == "42"
    error_message = "Caller tags must reach the cluster, the security group and the access entries."
  }
}

# B3: governance tags win over caller tags.
run "governance_tags_win" {
  command = plan

  variables {
    tags = { Name = "spoofed", ManagedBy = "someone", Application = "other", Environment = "other" }
  }

  assert {
    condition     = aws_eks_cluster.this.tags["Name"] == "shop-dev-core" && aws_eks_cluster.this.tags["ManagedBy"] == "Terraform" && aws_eks_cluster.this.tags["Application"] == "shop" && aws_eks_cluster.this.tags["Environment"] == "dev"
    error_message = "Governance tags must override caller tags."
  }

  assert {
    condition     = aws_eks_access_entry.this["platform_admin"].tags["Name"] == "shop-dev-core-platform_admin" && aws_eks_access_entry.this["platform_admin"].tags["ManagedBy"] == "Terraform"
    error_message = "Access entries must carry governance tags with their own Name."
  }
}

run "tags_reject_case_variant_of_governance_key" {
  command = plan

  variables {
    tags = { name = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_reject_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:owner" = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_reject_more_than_46" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_reject_case_duplicate_keys" {
  command = plan

  variables {
    tags = { Team = "a", team = "b" }
  }

  expect_failures = [var.tags]
}

# B4: environment is a label only.
run "environment_rejects_unknown_value" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_prod_changes_only_the_label" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_eks_cluster.this.name == "shop-prod-core" && aws_eks_cluster.this.tags["Environment"] == "prod"
    error_message = "prod must change only the name and the Environment tag."
  }

  assert {
    condition     = aws_eks_cluster.this.deletion_protection == true && aws_eks_cluster.this.vpc_config[0].endpoint_public_access == false && aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions == false && output.alarm_arns == {}
    error_message = "No default may depend on environment."
  }
}

# B5: name length and characters.
run "name_at_100_characters_is_accepted" {
  command = plan

  variables {
    name = "abcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghija"
  }

  assert {
    condition     = length(aws_eks_cluster.this.name) == 100
    error_message = "A 100-character rendered name must be accepted."
  }
}

run "name_over_100_characters_is_rejected" {
  command = plan

  variables {
    name = "abcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijab"
  }

  expect_failures = [var.name]
}

run "name_rejects_invalid_characters" {
  command = plan

  variables {
    name = "core.cluster"
  }

  expect_failures = [var.name]
}

run "application_rejects_leading_hyphen" {
  command = plan

  variables {
    application = "-shop"
  }

  expect_failures = [var.application]
}

# B6: key contract.
run "key_rejects_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/eks"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_rejects_alias_arn" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/eks"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_rejects_bare_key_id" {
  command = plan

  variables {
    kms_key_arn = "0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_empty" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "key_rejects_disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_rejects_aws_managed_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_rejects_rsa_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_rejects_wrong_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_rejects_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# X19: the key must be in the cluster's Region and partition.
run "key_rejects_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_accepts_multi_region_key_arn" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = aws_eks_cluster.this.encryption_config[0].provider[0].key_arn == var.kms_key_arn && aws_eks_cluster.this.encryption_config[0].resources == toset(["secrets"])
    error_message = "The cluster must encrypt with the supplied key and resources = [\"secrets\"]."
  }
}

# G1: a changed key replaces the cluster instead of being silently ignored.
run "key_replacement_original" {
  command = apply

  variables {
    protection = { deletion_protection = false }
  }
}

run "key_replacement_changed_key_replaces_cluster" {
  command = apply

  variables {
    protection  = { deletion_protection = false }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/7a1e2b3c-4d5e-4f60-8a1b-2c3d4e5f6a7b"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/7a1e2b3c-4d5e-4f60-8a1b-2c3d4e5f6a7b"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = output.arn != run.key_replacement_original.arn
    error_message = "A changed kms_key_arn must replace the cluster (new ARN), not update it in place."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "The kms_key_arn output must read back the new key."
  }
}

run "key_replacement_same_key_keeps_cluster" {
  command = apply

  variables {
    protection  = { deletion_protection = false }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/7a1e2b3c-4d5e-4f60-8a1b-2c3d4e5f6a7b"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/7a1e2b3c-4d5e-4f60-8a1b-2c3d4e5f6a7b"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = output.arn == run.key_replacement_changed_key_replaces_cluster.arn
    error_message = "An unchanged key must not replace the cluster."
  }
}

# B7: integration contracts reject wrong shapes.
run "contract_rejects_bad_vpc_id" {
  command = plan

  variables {
    network = { vpc_id = "vpc-123", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
  }

  expect_failures = [var.network]
}

run "contract_rejects_bad_subnet_id" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "sg-0bbbbbbbbbbbbbbbb"] }
  }

  expect_failures = [var.network]
}

run "contract_rejects_single_subnet" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa"] }
  }

  expect_failures = [var.network]
}

run "contract_rejects_bad_security_group_id" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"], security_group_ids = ["subnet-0ccccccccccccccc"] }
  }

  expect_failures = [var.network]
}

run "contract_rejects_cidr_with_host_bits" {
  command = plan

  variables {
    endpoint = { public_access = true, public_access_cidrs = ["203.0.113.7/24"] }
  }

  expect_failures = [var.endpoint]
}

run "contract_rejects_sts_session_principal" {
  command = plan

  variables {
    access = {
      bootstrap_cluster_creator_admin = true
      entries = {
        session = { principal_arn = "arn:aws:sts::111122223333:assumed-role/admin/session" }
      }
    }
  }

  expect_failures = [var.access]
}

run "contract_rejects_service_linked_role_principal" {
  command = plan

  variables {
    access = {
      bootstrap_cluster_creator_admin = true
      entries = {
        slr = { principal_arn = "arn:aws:iam::111122223333:role/aws-service-role/eks.amazonaws.com/AWSServiceRoleForAmazonEKS" }
      }
    }
  }

  expect_failures = [var.access]
}

run "contract_rejects_bad_entry_key" {
  command = plan

  variables {
    access = {
      bootstrap_cluster_creator_admin = true
      entries = {
        "Platform-Admin" = { principal_arn = "arn:aws:iam::111122223333:role/platform-admin" }
      }
    }
  }

  expect_failures = [var.access]
}

run "contract_rejects_bad_policy_arn" {
  command = plan

  variables {
    access = {
      bootstrap_cluster_creator_admin = true
      entries = {
        team = {
          principal_arn = "arn:aws:iam::111122223333:role/team"
          policies = {
            admin = { policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess" }
          }
        }
      }
    }
  }

  expect_failures = [var.access]
}

run "contract_rejects_bad_permissions_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/not-a-policy"
  }

  expect_failures = [var.permissions_boundary_arn]
}

# B8: alarms off by default (above); keys when on; disabled and thresholds.
run "alarms_on_create_every_key" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["apiserver_5xx", "apiserver_throttled_429", "etcd_db_in_use", "scheduler_errors", "unschedulable_pods"])
    error_message = "alarms.create = true must create every documented alarm key."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/EKS" && alarm.dimensions.ClusterName == "shop-dev-core" && alarm.period == 60])
    error_message = "Every alarm must use AWS/EKS with the cluster name dimension and a 60-second period."
  }

  assert {
    condition     = local.alarms["etcd_db_in_use"].threshold == 6000000000 && local.alarms["etcd_db_in_use"].statistic == "Maximum" && local.alarms["etcd_db_in_use"].metric_name == "etcd_mvcc_db_total_size_in_use_in_bytes"
    error_message = "etcd_db_in_use must alarm at 75 percent of the 8 GB standard limit (6e9 bytes, Maximum)."
  }

  assert {
    condition     = local.alarms["unschedulable_pods"].datapoints_to_alarm == 5 && local.alarms["unschedulable_pods"].evaluation_periods == 5 && local.alarms["apiserver_5xx"].datapoints_to_alarm == 3 && local.alarms["apiserver_5xx"].evaluation_periods == 5
    error_message = "unschedulable_pods must use 5 of 5 and the other counters 3 of 5."
  }
}

run "alarms_disabled_and_thresholds" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["scheduler_errors"], thresholds = { apiserver_5xx = 10 } }
  }

  assert {
    condition     = !contains(keys(output.alarm_arns), "scheduler_errors") && length(output.alarm_arns) == 4
    error_message = "disabled must skip the listed alarm key."
  }

  assert {
    condition     = local.alarms["apiserver_5xx"].threshold == 10 && local.alarms["apiserver_throttled_429"].threshold == 1
    error_message = "thresholds must override only the listed key."
  }
}

run "alarms_reject_unknown_disabled_key" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["cpu"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_reject_unknown_threshold_key" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu = 80 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_reject_bad_topic" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "ops" }
  }

  expect_failures = [var.alarms]
}

# B9: the boundary input is validated here and passed unchanged to the cluster role (iam.tf).
run "permissions_boundary_accepted" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/shop-dev-core-cluster"
    error_message = "The cluster role must come from the security/iam/role child."
  }
}

# X1 to X6: endpoint combinations and quota.
run "endpoint_rejects_both_off" {
  command = plan

  variables {
    endpoint = { private_access = false, public_access = false }
  }

  expect_failures = [var.endpoint]
}

run "endpoint_public_needs_cidrs" {
  command = plan

  variables {
    endpoint = { public_access = true }
  }

  expect_failures = [var.endpoint]
}

run "endpoint_any_cidr_needs_opt_in" {
  command = plan

  variables {
    endpoint = { public_access = true, public_access_cidrs = ["0.0.0.0/0"] }
  }

  expect_failures = [var.endpoint]
}

run "endpoint_any_cidr_with_opt_in" {
  command = plan

  variables {
    endpoint = { public_access = true, public_access_cidrs = ["0.0.0.0/0"], allow_any_cidr = true }
  }

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].public_access_cidrs == toset(["0.0.0.0/0"])
    error_message = "allow_any_cidr must accept 0.0.0.0/0."
  }
}

run "endpoint_rejects_cidrs_with_public_off" {
  command = plan

  variables {
    endpoint = { public_access_cidrs = ["203.0.113.0/24"] }
  }

  expect_failures = [var.endpoint]
}

run "endpoint_rejects_ipv6_cidr_on_ipv4_cluster" {
  command = plan

  variables {
    endpoint = { public_access = true, public_access_cidrs = ["2001:db8::/32"] }
  }

  expect_failures = [var.endpoint]
}

run "endpoint_accepts_ipv6_cidr_on_ipv6_cluster" {
  command = plan

  variables {
    kubernetes = { version = "1.33", ip_family = "ipv6" }
    endpoint   = { public_access = true, public_access_cidrs = ["2001:db8::/32", "203.0.113.0/24"] }
  }

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_public_access == true && aws_eks_cluster.this.vpc_config[0].endpoint_private_access == true && aws_eks_cluster.this.kubernetes_network_config[0].ip_family == "ipv6"
    error_message = "Public and private endpoints with IPv6 CIDRs must be accepted on an ipv6 cluster."
  }
}

run "endpoint_rejects_more_than_40_cidrs" {
  command = plan

  variables {
    endpoint = { public_access = true, public_access_cidrs = [for index in range(41) : "203.0.113.${index}/32"] }
  }

  expect_failures = [var.endpoint]
}

run "endpoint_accepts_40_cidrs" {
  command = plan

  variables {
    endpoint = { public_access = true, public_access_cidrs = [for index in range(40) : "203.0.113.${index}/32"] }
  }

  assert {
    condition     = length(aws_eks_cluster.this.vpc_config[0].public_access_cidrs) == 40
    error_message = "40 public access CIDRs must be accepted."
  }
}

# X7 and X23: security groups.
run "security_groups_reject_more_than_4" {
  command = plan

  variables {
    network = {
      vpc_id             = "vpc-0123456789abcdef0"
      subnet_ids         = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
      security_group_ids = ["sg-0aaaaaaaaaaaaaaaa", "sg-0bbbbbbbbbbbbbbbb", "sg-0cccccccccccccccc", "sg-0dddddddddddddddd"]
    }
  }

  expect_failures = [var.network]
}

run "security_groups_accept_4_without_module_group" {
  command = plan

  variables {
    security_group = { create = false }
    network = {
      vpc_id             = "vpc-0123456789abcdef0"
      subnet_ids         = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
      security_group_ids = ["sg-0aaaaaaaaaaaaaaaa", "sg-0bbbbbbbbbbbbbbbb", "sg-0cccccccccccccccc", "sg-0dddddddddddddddd"]
    }
  }

  assert {
    condition     = length(aws_security_group.this) == 0 && output.security_group_id == null && length(aws_eks_cluster.this.vpc_config[0].security_group_ids) == 4
    error_message = "create = false must create no group and pass only the caller's groups."
  }
}

run "security_group_rules_need_module_group" {
  command = plan

  variables {
    security_group = { create = false, api_ingress = { vpn = { cidr_ipv4 = "10.10.0.0/16" } } }
  }

  expect_failures = [var.security_group]
}

run "security_group_rule_needs_exactly_one_source" {
  command = plan

  variables {
    security_group = { api_ingress = { vpn = { cidr_ipv4 = "10.10.0.0/16", prefix_list_id = "pl-0123456789abcdef0" } } }
  }

  expect_failures = [var.security_group]
}

run "security_group_rule_rejects_no_source" {
  command = plan

  variables {
    security_group = { api_ingress = { vpn = { description = "VPN" } } }
  }

  expect_failures = [var.security_group]
}

run "security_group_rejects_reserved_name_prefix" {
  command = plan

  variables {
    application = "sg"
  }

  expect_failures = [var.security_group]
}

run "security_group_rules_render_tcp_443" {
  command = plan

  variables {
    security_group = {
      api_ingress = {
        vpn     = { cidr_ipv4 = "10.10.0.0/16", description = "Corporate VPN" }
        bastion = { security_group_id = "sg-0eeeeeeeeeeeeeeee" }
      }
    }
  }

  assert {
    condition     = alltrue([for rule in aws_vpc_security_group_ingress_rule.api : rule.ip_protocol == "tcp" && rule.from_port == 443 && rule.to_port == 443])
    error_message = "Every api_ingress rule must be TCP 443."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.api["vpn"].cidr_ipv4 == "10.10.0.0/16" && aws_vpc_security_group_ingress_rule.api["bastion"].referenced_security_group_id == "sg-0eeeeeeeeeeeeeeee" && aws_vpc_security_group_ingress_rule.api["bastion"].description == "Kubernetes API from bastion"
    error_message = "api_ingress sources and the default description must be rendered."
  }
}

# X8: lock-out guard.
run "access_requires_cluster_admin_entry" {
  command = plan

  variables {
    access = {
      entries = {
        viewer = {
          principal_arn = "arn:aws:iam::111122223333:role/viewer"
          policies      = { view = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy" } }
        }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_rejects_namespaced_cluster_admin_as_guard" {
  command = plan

  variables {
    access = {
      entries = {
        team = {
          principal_arn = "arn:aws:iam::111122223333:role/team"
          policies      = { admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy", scope_type = "namespace", namespaces = ["team"] } }
        }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_creator_admin_needs_no_entry" {
  command = plan

  variables {
    access = { bootstrap_cluster_creator_admin = true }
  }

  assert {
    condition     = aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions == true && length(aws_eks_access_entry.this) == 0
    error_message = "bootstrap_cluster_creator_admin = true must be accepted without entries."
  }
}

# X9 to X14: access-entry rules.
run "access_non_standard_rejects_groups" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          policies      = { cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" } }
        }
        nodes = { principal_arn = "arn:aws:iam::111122223333:role/nodes", type = "EC2_LINUX", kubernetes_groups = ["ops"] }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_non_standard_rejects_user_principal" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          policies      = { cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" } }
        }
        nodes = { principal_arn = "arn:aws:iam::111122223333:user/nodes", type = "EC2_LINUX" }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_non_standard_rejects_other_account" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          policies      = { cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" } }
        }
        nodes = { principal_arn = "arn:aws:iam::444455556666:role/nodes", type = "EC2_LINUX" }
      }
    }
  }

  expect_failures = [aws_eks_access_entry.this]
}

run "access_standard_accepts_other_account" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::444455556666:role/platform-admin"
          policies      = { cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" } }
        }
        nodes = { principal_arn = "arn:aws:iam::111122223333:role/nodes", type = "EC2_LINUX" }
      }
    }
  }

  assert {
    condition     = aws_eks_access_entry.this["nodes"].type == "EC2_LINUX" && aws_eks_access_entry.this["platform_admin"].principal_arn == "arn:aws:iam::444455556666:role/platform-admin"
    error_message = "A cross-account STANDARD entry and a same-account EC2_LINUX entry must be accepted."
  }
}

run "access_rejects_reserved_user_name" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          user_name     = "system:admin"
          policies      = { cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" } }
        }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_rejects_session_name_without_colon" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          user_name     = "admin{{SessionName}}"
          policies      = { cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" } }
        }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_accepts_session_name_after_colon" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn     = "arn:aws:iam::111122223333:role/platform-admin"
          user_name         = "admin:{{SessionName}}"
          kubernetes_groups = ["platform"]
          policies          = { cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" } }
          tags              = { Team = "platform" }
        }
      }
    }
  }

  assert {
    condition     = aws_eks_access_entry.this["platform_admin"].user_name == "admin:{{SessionName}}" && aws_eks_access_entry.this["platform_admin"].kubernetes_groups == toset(["platform"]) && aws_eks_access_entry.this["platform_admin"].tags["Team"] == "platform"
    error_message = "user_name, kubernetes_groups and entry tags must be rendered."
  }
}

run "access_rejects_duplicate_principal" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          policies      = { cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" } }
        }
        again = { principal_arn = "arn:aws:iam::111122223333:role/platform-admin" }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_namespace_scope_needs_namespaces" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          policies = {
            cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" }
            edit          = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy", scope_type = "namespace" }
          }
        }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_cluster_scope_rejects_namespaces" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          policies      = { cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy", namespaces = ["default"] } }
        }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_rejects_unknown_type" {
  command = plan

  variables {
    access = {
      bootstrap_cluster_creator_admin = true
      entries = {
        nodes = { principal_arn = "arn:aws:iam::111122223333:role/nodes", type = "EC2_MAC" }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_rejects_unknown_scope_type" {
  command = plan

  variables {
    access = {
      bootstrap_cluster_creator_admin = true
      entries = {
        team = {
          principal_arn = "arn:aws:iam::111122223333:role/team"
          policies      = { view = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy", scope_type = "account" } }
        }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_namespace_scope_renders_namespaces" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          policies = {
            cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" }
            edit          = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy", scope_type = "namespace", namespaces = ["team-a", "team-b"] }
          }
        }
      }
    }
  }

  assert {
    condition     = aws_eks_access_policy_association.this["platform_admin/edit"].access_scope[0].type == "namespace" && aws_eks_access_policy_association.this["platform_admin/edit"].access_scope[0].namespaces == toset(["team-a", "team-b"])
    error_message = "A namespace-scoped association must carry its namespaces."
  }

  assert {
    condition     = aws_eks_access_policy_association.this["platform_admin/cluster_admin"].access_scope[0].type == "cluster" && aws_eks_access_policy_association.this["platform_admin/cluster_admin"].access_scope[0].namespaces == null
    error_message = "A cluster-scoped association must carry no namespaces."
  }
}

# X24: the policy must exist in the EKS access policy list.
run "access_rejects_unknown_access_policy" {
  command = plan

  variables {
    access = {
      entries = {
        platform_admin = {
          principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
          policies = {
            cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" }
            made_up       = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSMadeUpPolicy" }
          }
        }
      }
    }
  }

  expect_failures = [aws_eks_access_policy_association.this]
}

# X16 and X18: control-plane settings (X15 and X17 are gone: tier and egress are fixed).
run "control_plane_settings_render" {
  command = plan

  variables {
    control_plane = {
      event_ttl                   = "30m"
      service_node_port_range     = { min_port = 30000, max_port = 32000 }
      terminated_pod_gc_threshold = 500
      scheduler_scoring_strategy  = { type = "MostAllocated", resource_weights = { cpu = 2, memory = 1 } }
    }
  }

  assert {
    condition     = aws_eks_cluster.this.kube_api_server_config[0].event_ttl == "30m" && aws_eks_cluster.this.kube_api_server_config[0].service_node_port_range[0].min_port == 30000 && aws_eks_cluster.this.kube_api_server_config[0].service_node_port_range[0].max_port == 32000
    error_message = "event_ttl and the node port range must be rendered."
  }

  assert {
    condition     = aws_eks_cluster.this.kube_controller_manager_config[0].pod_gc_controller_config[0].terminated_pod_gc_threshold == 500 && length(aws_eks_cluster.this.kube_controller_manager_config[0].horizontal_pod_autoscaler_controller_config) == 0
    error_message = "The GC threshold must be rendered and no HPA setting sent."
  }

  assert {
    condition     = aws_eks_cluster.this.kube_scheduler_config[0].node_resources_fit[0].scoring_strategy[0].type == "MostAllocated" && length(aws_eks_cluster.this.kube_scheduler_config[0].node_resources_fit[0].scoring_strategy[0].resource) == 2
    error_message = "The scoring strategy must be rendered."
  }

  assert {
    condition     = aws_eks_cluster.this.control_plane_scaling_config[0].tier == "standard"
    error_message = "The tier must stay standard with component settings."
  }
}

run "control_plane_accepts_event_ttl_in_hours" {
  command = plan

  variables {
    control_plane = { event_ttl = "1h" }
  }

  assert {
    condition     = aws_eks_cluster.this.kube_api_server_config[0].event_ttl == "1h" && length(aws_eks_cluster.this.kube_api_server_config[0].service_node_port_range) == 0
    error_message = "event_ttl 1h must be accepted on its own."
  }
}

run "control_plane_rejects_node_port_below_10260" {
  command = plan

  variables {
    control_plane = { service_node_port_range = { min_port = 10259 } }
  }

  expect_failures = [var.control_plane]
}

run "control_plane_rejects_node_port_min_above_max" {
  command = plan

  variables {
    control_plane = { service_node_port_range = { min_port = 32000, max_port = 31000 } }
  }

  expect_failures = [var.control_plane]
}

run "control_plane_rejects_short_event_ttl" {
  command = plan

  variables {
    control_plane = { event_ttl = "5m" }
  }

  expect_failures = [var.control_plane]
}

run "control_plane_rejects_long_event_ttl" {
  command = plan

  variables {
    control_plane = { event_ttl = "2h" }
  }

  expect_failures = [var.control_plane]
}

run "control_plane_rejects_multi_unit_event_ttl" {
  command = plan

  variables {
    control_plane = { event_ttl = "1h30m" }
  }

  expect_failures = [var.control_plane]
}

run "control_plane_rejects_gc_threshold_above_12500" {
  command = plan

  variables {
    control_plane = { terminated_pod_gc_threshold = 12501 }
  }

  expect_failures = [var.control_plane]
}

run "control_plane_rejects_unknown_scoring_type" {
  command = plan

  variables {
    control_plane = { scheduler_scoring_strategy = { type = "Balanced" } }
  }

  expect_failures = [var.control_plane]
}

run "control_plane_rejects_weight_out_of_range" {
  command = plan

  variables {
    control_plane = { scheduler_scoring_strategy = { resource_weights = { cpu = 101 } } }
  }

  expect_failures = [var.control_plane]
}

# X20: subnets.
run "subnets_reject_other_vpc" {
  command = plan

  override_data {
    target = data.aws_subnet.this["subnet-0bbbbbbbbbbbbbbbb"]
    values = { vpc_id = "vpc-0fedcba9876543210", available_ip_address_count = 250, outpost_arn = "", availability_zone_id = "use1-az2" }
  }

  expect_failures = [data.aws_subnet.this]
}

run "subnets_reject_fewer_than_6_free_ips" {
  command = plan

  override_data {
    target = data.aws_subnet.this["subnet-0bbbbbbbbbbbbbbbb"]
    values = { vpc_id = "vpc-0123456789abcdef0", available_ip_address_count = 5, outpost_arn = "", availability_zone_id = "use1-az2" }
  }

  expect_failures = [data.aws_subnet.this]
}

run "subnets_reject_outpost" {
  command = plan

  override_data {
    target = data.aws_subnet.this["subnet-0bbbbbbbbbbbbbbbb"]
    values = { vpc_id = "vpc-0123456789abcdef0", available_ip_address_count = 250, outpost_arn = "arn:aws:outposts:us-east-1:111122223333:outpost/op-0123456789abcdef0", availability_zone_id = "use1-az2" }
  }

  expect_failures = [data.aws_subnet.this]
}

run "subnets_reject_unsupported_az_id" {
  command = plan

  override_data {
    target = data.aws_subnet.this["subnet-0bbbbbbbbbbbbbbbb"]
    values = { vpc_id = "vpc-0123456789abcdef0", available_ip_address_count = 250, outpost_arn = "", availability_zone_id = "use1-az3" }
  }

  expect_failures = [data.aws_subnet.this]
}

run "subnets_reject_single_az" {
  command = plan

  override_data {
    target = data.aws_subnet.this["subnet-0bbbbbbbbbbbbbbbb"]
    values = { vpc_id = "vpc-0123456789abcdef0", available_ip_address_count = 250, outpost_arn = "", availability_zone_id = "use1-az1" }
  }

  expect_failures = [aws_eks_cluster.this]
}

# X21: VPC DNS.
run "vpc_rejects_dns_hostnames_off" {
  command = plan

  override_data {
    target = data.aws_vpc.this
    values = {
      cidr_block              = "10.0.0.0/16"
      cidr_block_associations = [{ association_id = "vpc-cidr-assoc-0a1b2c3d4e5f60718", cidr_block = "10.0.0.0/16", state = "associated" }]
      enable_dns_support      = true
      enable_dns_hostnames    = false
    }
  }

  expect_failures = [data.aws_vpc.this]
}

# X22: version.
run "version_rejects_bad_format" {
  command = plan

  variables {
    kubernetes = { version = "1.3" }
  }

  expect_failures = [var.kubernetes]
}

run "version_rejects_extended_support" {
  command = plan

  override_data {
    target = data.aws_eks_cluster_versions.this
    values = { cluster_versions = [{ cluster_version = "1.33", version_status = "EXTENDED_SUPPORT" }] }
  }

  expect_failures = [data.aws_eks_cluster_versions.this]
}

run "version_rejects_unknown_version" {
  command = plan

  override_data {
    target = data.aws_eks_cluster_versions.this
    values = { cluster_versions = [] }
  }

  expect_failures = [data.aws_eks_cluster_versions.this]
}

# Service CIDR and X25 (O22: containment test on IPv4 prefixes).
run "service_cidr_renders" {
  command = plan

  variables {
    kubernetes = { version = "1.33", service_ipv4_cidr = "172.20.0.0/16" }
  }

  assert {
    condition     = aws_eks_cluster.this.kubernetes_network_config[0].service_ipv4_cidr == "172.20.0.0/16"
    error_message = "service_ipv4_cidr must be rendered."
  }
}

run "service_cidr_rejects_public_range" {
  command = plan

  variables {
    kubernetes = { version = "1.33", service_ipv4_cidr = "100.64.0.0/16" }
  }

  expect_failures = [var.kubernetes]
}

run "service_cidr_rejects_prefix_25" {
  command = plan

  variables {
    kubernetes = { version = "1.33", service_ipv4_cidr = "172.20.0.0/25" }
  }

  expect_failures = [var.kubernetes]
}

run "service_cidr_rejects_host_bits" {
  command = plan

  variables {
    kubernetes = { version = "1.33", service_ipv4_cidr = "172.20.1.0/16" }
  }

  expect_failures = [var.kubernetes]
}

run "service_cidr_rejects_ipv6_family" {
  command = plan

  variables {
    kubernetes = { version = "1.33", ip_family = "ipv6", service_ipv4_cidr = "172.20.0.0/16" }
  }

  expect_failures = [var.kubernetes]
}

run "service_cidr_rejects_range_inside_vpc" {
  command = plan

  variables {
    kubernetes = { version = "1.33", service_ipv4_cidr = "10.0.128.0/20" }
  }

  expect_failures = [aws_eks_cluster.this]
}

run "service_cidr_rejects_range_containing_vpc" {
  command = plan

  variables {
    kubernetes = { version = "1.33", service_ipv4_cidr = "10.0.0.0/12" }
  }

  expect_failures = [aws_eks_cluster.this]
}

run "service_cidr_rejects_overlap_with_secondary_vpc_cidr" {
  command = plan

  variables {
    kubernetes = { version = "1.33", service_ipv4_cidr = "172.20.0.0/16" }
  }

  override_data {
    target = data.aws_vpc.this
    values = {
      cidr_block = "10.0.0.0/16"
      cidr_block_associations = [
        { association_id = "vpc-cidr-assoc-0a1b2c3d4e5f60718", cidr_block = "10.0.0.0/16", state = "associated" },
        { association_id = "vpc-cidr-assoc-0a1b2c3d4e5f60719", cidr_block = "172.20.64.0/18", state = "associated" },
      ]
      enable_dns_support   = true
      enable_dns_hostnames = true
    }
  }

  expect_failures = [aws_eks_cluster.this]
}

run "service_cidr_accepts_adjacent_range" {
  command = plan

  variables {
    kubernetes = { version = "1.33", service_ipv4_cidr = "10.1.0.0/16" }
  }

  assert {
    condition     = aws_eks_cluster.this.kubernetes_network_config[0].service_ipv4_cidr == "10.1.0.0/16"
    error_message = "A service CIDR next to, but not overlapping, the VPC must be accepted."
  }
}

# Logging.
run "logging_empty_creates_no_log_group" {
  command = plan

  variables {
    logging = { types = [] }
  }

  assert {
    condition     = output.log_group_name == null && output.log_group_arn == null && length(aws_eks_cluster.this.enabled_cluster_log_types) == 0
    error_message = "Empty logging.types must create no log group and enable no log type."
  }
}

run "logging_subset_of_types" {
  command = plan

  variables {
    logging = { types = ["audit", "authenticator"], retention_in_days = 365 }
  }

  assert {
    condition     = aws_eks_cluster.this.enabled_cluster_log_types == toset(["audit", "authenticator"]) && output.log_group_name == "/aws/eks/shop-dev-core/cluster"
    error_message = "A subset of log types must be enabled and the log group still created."
  }
}

run "logging_rejects_unknown_type" {
  command = plan

  variables {
    logging = { types = ["api", "kubelet"] }
  }

  expect_failures = [var.logging]
}

run "logging_rejects_bad_retention" {
  command = plan

  variables {
    logging = { retention_in_days = 10 }
  }

  expect_failures = [var.logging]
}

# HA and protection switches.
run "zonal_shift_and_protection_off" {
  command = plan

  variables {
    ha         = { zonal_shift = false }
    protection = { deletion_protection = false }
  }

  assert {
    condition     = aws_eks_cluster.this.zonal_shift_config[0].enabled == false && aws_eks_cluster.this.deletion_protection == false
    error_message = "ha.zonal_shift and protection.deletion_protection must reach the cluster."
  }
}

# Remaining single-input validations, one negative each.
run "tags_reject_invalid_characters" {
  command = plan

  variables {
    tags = { "bad#key" = "x" }
  }

  expect_failures = [var.tags]
}

run "kubernetes_rejects_unknown_ip_family" {
  command = plan

  variables {
    kubernetes = { version = "1.33", ip_family = "dual" }
  }

  expect_failures = [var.kubernetes]
}

run "security_group_rejects_bad_rule_key" {
  command = plan

  variables {
    security_group = { api_ingress = { VPN = { cidr_ipv4 = "10.10.0.0/16" } } }
  }

  expect_failures = [var.security_group]
}

run "security_group_rejects_cidr_with_host_bits" {
  command = plan

  variables {
    security_group = { api_ingress = { vpn = { cidr_ipv4 = "10.10.0.1/16" } } }
  }

  expect_failures = [var.security_group]
}

run "security_group_rejects_bad_description" {
  command = plan

  variables {
    security_group = { api_ingress = { vpn = { cidr_ipv4 = "10.10.0.0/16", description = "VPN <corp>" } } }
  }

  expect_failures = [var.security_group]
}

run "access_rejects_duplicate_kubernetes_groups" {
  command = plan

  variables {
    access = {
      bootstrap_cluster_creator_admin = true
      entries = {
        team = { principal_arn = "arn:aws:iam::111122223333:role/team", kubernetes_groups = ["dev", "dev"] }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_rejects_entry_tag_with_aws_prefix" {
  command = plan

  variables {
    access = {
      bootstrap_cluster_creator_admin = true
      entries = {
        team = { principal_arn = "arn:aws:iam::111122223333:role/team", tags = { "aws:team" = "x" } }
      }
    }
  }

  expect_failures = [var.access]
}

run "access_rejects_principal_in_other_partition" {
  command = plan

  variables {
    access = {
      bootstrap_cluster_creator_admin = true
      entries = {
        team = { principal_arn = "arn:aws-cn:iam::111122223333:role/team" }
      }
    }
  }

  expect_failures = [aws_eks_access_entry.this]
}

run "alarms_reject_zero_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { apiserver_5xx = 0 } }
  }

  expect_failures = [var.alarms]
}

# Backup (standard 03 section 3.2): storage/backup child, vault encrypted with kms_key_arn.
run "backup_default" {
  command = plan

  assert {
    condition     = length(module.backup) == 1 && local.backup_vault.create && local.backup_vault.arn == null
    error_message = "Backup is on by default and creates the vault."
  }

  assert {
    condition     = local.backup_rules.daily.schedule == "cron(0 5 ? * * *)" && local.backup_rules.daily.lifecycle.delete_after == 35 && length(local.backup_rules.daily.copy_actions) == 0
    error_message = "One daily rule at 05:00 UTC keeps recovery points 35 days with no copy."
  }

  assert {
    condition     = keys(local.backup_selections) == ["eks"] && local.backup_selections.eks.resources == ["arn:aws:eks:us-east-1:111122223333:cluster/shop-dev-core"]
    error_message = "The one selection names this cluster by ARN."
  }

  assert {
    condition     = module.backup[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
    error_message = "The backup vault is encrypted with kms_key_arn."
  }
}

run "backup_existing_vault_and_copy" {
  command = plan

  variables {
    backup = {
      vault             = "existing"
      vault_arn         = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-eks"
      retention_days    = 14
      schedule          = "cron(0 2 ? * * *)"
      copy_to_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:dr-eks"
    }
  }

  assert {
    condition     = local.backup_vault == { create = false, arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-eks" }
    error_message = "vault = existing passes the vault ARN and creates no vault."
  }

  assert {
    condition     = local.backup_rules.daily.copy_actions == { copy = { destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:dr-eks", lifecycle = { delete_after = 14 } } } && local.backup_rules.daily.lifecycle.delete_after == 14 && local.backup_rules.daily.schedule == "cron(0 2 ? * * *)"
    error_message = "Retention, schedule and the copy action follow the backup input."
  }
}

run "backup_off" {
  command = plan

  variables {
    backup = { create = false }
  }

  assert {
    condition     = length(module.backup) == 0 && output.backup_plan_arn == null && output.backup_vault_arn == null
    error_message = "backup.create = false calls no child and nulls the backup outputs."
  }
}

run "backup_rejects_existing_without_arn" {
  command = plan

  variables {
    backup = { vault = "existing" }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_create_with_arn" {
  command = plan

  variables {
    backup = { vault_arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-eks" }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_rate_schedule" {
  command = plan

  variables {
    backup = { schedule = "rate(1 day)" }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_zero_retention" {
  command = plan

  variables {
    backup = { retention_days = 0 }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_bad_copy_vault_arn" {
  command = plan

  variables {
    backup = { copy_to_vault_arn = "arn:aws:s3:::dr-bucket" }
  }

  expect_failures = [var.backup]
}
