variables {
  application        = "shop"
  environment        = "prod"
  name               = "main"
  kubernetes_version = "1.36"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  access             = { admins = { principal_arn = "arn:aws:iam::111122223333:role/admin", permissions = { cluster_admin = [] } } }
  node_groups        = { main = { instance_types = ["m7g.large"] } }
}

mock_provider "aws" {


  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_eks_cluster_versions" {
    defaults = { cluster_versions = [{ cluster_version = "1.36", version_status = "STANDARD_SUPPORT", cluster_type = "eks", default_platform_version = "eks.1", default_version = false, end_of_extended_support_date = "", end_of_standard_support_date = "", kubernetes_patch_version = "1.36.1", release_date = "" }] }
  }

  mock_data "aws_eks_addon_version" {
    defaults = { version = "v1.0.0-eksbuild.1" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { insecure_value = "1.36.1-20261220" }
  }

  mock_resource "aws_eks_cluster" {
    defaults = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", endpoint = "https://ABC.eks.amazonaws.com", certificate_authority = [{ data = "Q0E=" }], identity = [{ oidc = [{ issuer = "https://oidc.eks.us-east-1.amazonaws.com/id/ABC" }] }] }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 3 }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }
}

mock_provider "aws" {
  alias = "extended"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_eks_cluster_versions" {
    defaults = { cluster_versions = [{ cluster_version = "1.36", version_status = "EXTENDED_SUPPORT", cluster_type = "eks", default_platform_version = "eks.1", default_version = false, end_of_extended_support_date = "", end_of_standard_support_date = "", kubernetes_patch_version = "1.36.1", release_date = "" }] }
  }

  mock_data "aws_eks_addon_version" {
    defaults = { version = "v1.0.0-eksbuild.1" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { insecure_value = "1.36.1-20261220" }
  }

  mock_resource "aws_eks_cluster" {
    defaults = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", endpoint = "https://ABC.eks.amazonaws.com", certificate_authority = [{ data = "Q0E=" }], identity = [{ oidc = [{ issuer = "https://oidc.eks.us-east-1.amazonaws.com/id/ABC" }] }] }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 3 }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }
}

mock_provider "aws" {
  alias = "key_disabled"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Disabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_eks_cluster_versions" {
    defaults = { cluster_versions = [{ cluster_version = "1.36", version_status = "STANDARD_SUPPORT", cluster_type = "eks", default_platform_version = "eks.1", default_version = false, end_of_extended_support_date = "", end_of_standard_support_date = "", kubernetes_patch_version = "1.36.1", release_date = "" }] }
  }

  mock_data "aws_eks_addon_version" {
    defaults = { version = "v1.0.0-eksbuild.1" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { insecure_value = "1.36.1-20261220" }
  }

  mock_resource "aws_eks_cluster" {
    defaults = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", endpoint = "https://ABC.eks.amazonaws.com", certificate_authority = [{ data = "Q0E=" }], identity = [{ oidc = [{ issuer = "https://oidc.eks.us-east-1.amazonaws.com/id/ABC" }] }] }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 3 }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }
}

mock_provider "aws" {
  alias = "key_wrong_spec"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_eks_cluster_versions" {
    defaults = { cluster_versions = [{ cluster_version = "1.36", version_status = "STANDARD_SUPPORT", cluster_type = "eks", default_platform_version = "eks.1", default_version = false, end_of_extended_support_date = "", end_of_standard_support_date = "", kubernetes_patch_version = "1.36.1", release_date = "" }] }
  }

  mock_data "aws_eks_addon_version" {
    defaults = { version = "v1.0.0-eksbuild.1" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { insecure_value = "1.36.1-20261220" }
  }

  mock_resource "aws_eks_cluster" {
    defaults = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", endpoint = "https://ABC.eks.amazonaws.com", certificate_authority = [{ data = "Q0E=" }], identity = [{ oidc = [{ issuer = "https://oidc.eks.us-east-1.amazonaws.com/id/ABC" }] }] }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 3 }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }
}

mock_provider "aws" {
  alias = "key_other_region"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_eks_cluster_versions" {
    defaults = { cluster_versions = [{ cluster_version = "1.36", version_status = "STANDARD_SUPPORT", cluster_type = "eks", default_platform_version = "eks.1", default_version = false, end_of_extended_support_date = "", end_of_standard_support_date = "", kubernetes_patch_version = "1.36.1", release_date = "" }] }
  }

  mock_data "aws_eks_addon_version" {
    defaults = { version = "v1.0.0-eksbuild.1" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { insecure_value = "1.36.1-20261220" }
  }

  mock_resource "aws_eks_cluster" {
    defaults = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", endpoint = "https://ABC.eks.amazonaws.com", certificate_authority = [{ data = "Q0E=" }], identity = [{ oidc = [{ issuer = "https://oidc.eks.us-east-1.amazonaws.com/id/ABC" }] }] }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 3 }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  state_key = "base"
  command   = apply

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_eks_cluster.this.name == "shop-prod-main" && aws_eks_cluster.this.version == "1.36" && aws_eks_cluster.this.deletion_protection && aws_eks_cluster.this.upgrade_policy[0].support_type == "STANDARD" && !aws_eks_cluster.this.bootstrap_self_managed_addons
    error_message = "The cluster needs its version, protection and standard support."
  }

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_private_access && !aws_eks_cluster.this.vpc_config[0].endpoint_public_access
    error_message = "The API must be private."
  }

  assert {
    condition     = aws_eks_cluster.this.access_config[0].authentication_mode == "API" && !aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions
    error_message = "Nobody may get hidden admin rights."
  }

  assert {
    condition     = aws_eks_cluster.this.encryption_config[0].provider[0].key_arn == var.kms_key_arn
    error_message = "The data must be encrypted with the key."
  }

  assert {
    condition     = length(aws_eks_cluster.this.enabled_cluster_log_types) == 0 && length(module.log_group) == 0 && length(aws_eks_cluster.this.kube_scheduler_config) == 0
    error_message = "Logs and special settings must be off."
  }

  assert {
    condition     = jsonencode(sort([for addon in merge(aws_eks_addon.first, aws_eks_addon.main, aws_eks_addon.last) : addon.addon_name])) == jsonencode(["aws-ebs-csi-driver", "coredns", "eks-node-monitoring-agent", "eks-pod-identity-agent", "kube-proxy", "snapshot-controller", "vpc-cni"])
    error_message = "Exactly seven add-ons are on by default."
  }

  assert {
    condition     = jsonencode(keys(aws_eks_addon.first)) == jsonencode(["kube_proxy", "pod_identity_agent", "vpc_cni"])
    error_message = "The network must come before the nodes."
  }

  assert {
    condition     = aws_eks_addon.main["coredns"].addon_version == "v1.0.0-eksbuild.1" && data.aws_eks_addon_version.this["coredns"].kubernetes_version == "1.36" && !data.aws_eks_addon_version.this["coredns"].most_recent
    error_message = "Add-ons must follow the default version of AWS."
  }

  assert {
    condition     = jsonencode(keys(local.addon_roles)) == jsonencode(["ebs", "vpc_cni"]) && one(aws_eks_addon.first["vpc_cni"].pod_identity_association[*].service_account) == "aws-node"
    error_message = "Only add-ons that need rights get a role."
  }

  assert {
    condition     = jsonencode(local.addon_roles["vpc_cni"].managed) == jsonencode(["arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"]) && jsonencode(local.addon_roles["ebs"].managed) == jsonencode(["arn:aws:iam::aws:policy/AmazonEBSCSIDriverEKSClusterScopedPolicy"])
    error_message = "The disk driver may reach only disks of this cluster."
  }

  assert {
    condition     = jsondecode(aws_eks_addon.main["ebs"].configuration_values) == { controller = { k8sTagClusterId = "shop-prod-main" }, node = { hostNetwork = true } }
    error_message = "The disk driver must tag its disks and read the metadata without help of the hop limit."
  }

  assert {
    condition     = jsondecode(local.addon_policy_documents.ebs).Statement == [{ Sid = "UseDiskKeys", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKeyWithoutPlaintext"], Resource = [var.kms_key_arn] }, { Sid = "LetDisksUseKeys", Effect = "Allow", Action = ["kms:CreateGrant"], Resource = [var.kms_key_arn], Condition = { Bool = { "kms:GrantIsForAWSResource" = "true" } } }]
    error_message = "The disk driver must use the key, and may make grants only for AWS services."
  }

  assert {
    condition     = jsonencode(local.cluster_policies) == jsonencode(["arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"])
    error_message = "Without Windows the cluster role needs one policy."
  }

  assert {
    condition     = aws_eks_node_group.this["main"].ami_type == "AL2023_ARM_64_STANDARD" && aws_eks_node_group.this["main"].capacity_type == "ON_DEMAND" && aws_eks_node_group.this["main"].scaling_config[0].min_size == 1 && aws_eks_node_group.this["main"].scaling_config[0].max_size == 4 && aws_eks_node_group.this["main"].scaling_config[0].desired_size == 1 && aws_eks_node_group.this["main"].version == "1.36" && aws_eks_node_group.this["main"].node_repair_config[0].enabled && aws_eks_node_group.this["main"].update_config[0].max_unavailable_percentage == 33
    error_message = "The nodes must have their defaults."
  }

  assert {
    condition     = aws_launch_template.node["main"].metadata_options[0].http_tokens == "required" && aws_launch_template.node["main"].metadata_options[0].http_put_response_hop_limit == 1
    error_message = "Pods must not reach the rights of the node."
  }

  assert {
    condition     = aws_launch_template.node["main"].instance_type == "m7g.large" && length(aws_launch_template.node["main"].block_device_mappings) == 1 && aws_launch_template.node["main"].block_device_mappings[0].device_name == "/dev/xvda" && aws_launch_template.node["main"].block_device_mappings[0].ebs[0].encrypted == "true" && aws_launch_template.node["main"].block_device_mappings[0].ebs[0].kms_key_id == var.kms_key_arn && aws_launch_template.node["main"].block_device_mappings[0].ebs[0].volume_type == "gp3" && aws_launch_template.node["main"].block_device_mappings[0].ebs[0].volume_size == 20
    error_message = "The disk must be gp3, encrypted and 20 GiB."
  }

  assert {
    condition     = aws_eks_node_group.this["main"].launch_template[0].version == "3"
    error_message = "The nodes must use their template."
  }

  assert {
    condition     = aws_eks_access_policy_association.this["admins/cluster_admin"].policy_arn == "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" && aws_eks_access_policy_association.this["admins/cluster_admin"].access_scope[0].type == "cluster"
    error_message = "The admin must have the whole cluster."
  }

  assert {
    condition     = aws_eks_pod_identity_association.autoscaler[0].service_account == "cluster-autoscaler" && aws_eks_pod_identity_association.autoscaler[0].namespace == "kube-system"
    error_message = "The autoscaler must get its role."
  }

  assert {
    condition     = length(aws_eks_fargate_profile.this) + length(aws_eks_capability.this) + length(aws_eks_identity_provider_config.this) + length(aws_backup_selection.this) + length(aws_eks_pod_identity_association.app) == 0
    error_message = "Extras must be off."
  }

  assert {
    condition     = output.id == "shop-prod-main" && output.certificate_authority == "Q0E=" && output.oidc_issuer_url == "https://oidc.eks.us-east-1.amazonaws.com/id/ABC" && output.argocd_url == null && length(output.alarm_arns) == 0
    error_message = "The outputs must name the cluster."
  }
}

run "name_cannot_change" {
  state_key = "base"
  command   = plan

  variables {
    name = "other"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [terraform_data.fixed]
}

run "key_cannot_change" {
  state_key = "base"
  command   = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [terraform_data.fixed]
}

run "service_range_cannot_change" {
  state_key = "base"
  command   = plan

  variables {
    service_cidr = "10.100.0.0/16"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [terraform_data.fixed]
}

run "everything" {
  state_key = "full"
  command   = apply

  variables {
    tags                     = { Team = "platform" }
    extended_support         = true
    security_group_ids       = ["sg-0a1b2c3d4e5f60001"]
    service_cidr             = "10.100.0.0/16"
    zonal_shift              = true
    session_manager          = false
    deletion_protection      = false
    control_plane            = { tier = "tier-xl", event_ttl = "30m", node_ports = { from = 30000, to = 31000 }, finished_pods = 10000, pack_nodes = true }
    api                      = { from_cidrs = { vpn = "10.200.0.0/16" }, from_security_groups = { pipeline = "sg-0a1b2c3d4e5f60002" }, public = true, public_cidrs = ["203.0.113.0/24"] }
    logs                     = { create = true, types = ["audit"], retention_in_days = 30 }
    node_role                = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    oidc_provider            = { name = "okta", issuer_url = "https://example.okta.com", client_id = "eks", groups_claim = "groups" }
    backup                   = { plan_id = "plan", role_arn = "arn:aws:iam::111122223333:role/backup" }
    alarms                   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", disabled = ["api_throttled"], thresholds = { api_errors = 10 } }
    alerts                   = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }, quiet = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", events = ["update_started"], enabled = false } }
    fargate_profiles         = { reports = { selectors = [{ namespace = "reports", labels = { size = "small" } }] } }
    access = {
      admins = { principal_arn = "arn:aws:iam::111122223333:role/admin", permissions = { cluster_admin = [] } }
      team   = { principal_arn = "arn:aws:iam::111122223333:role/team", permissions = { edit = ["shop", "cart"], view = [] }, kubernetes_groups = ["shop"], user_name = "team" }
    }
    node_groups = {
      main = {
        instance_types     = ["m7i.large", "m7a.large"], spot = true, min_size = 0, max_size = 9, desired_size = 3, newest_image = true
        subnet_ids         = ["subnet-0a1b2c3d4e5f60001"], labels = { work = "batch" }, taints = [{ key = "work", value = "batch", effect = "NO_SCHEDULE" }]
        security_group_ids = ["sg-0a1b2c3d4e5f60003"], key_name = "ops", user_data = "x", detailed_monitoring = true
        disk               = { size = 100, iops = 4000, throughput = 250, encryption = "off" }, metadata = { imdsv2_only = false, hop_limit = 2 }, update_percent = 50, repair = false
      }
      bottle  = { instance_types = ["m7g.large"], ami_type = "BOTTLEROCKET_ARM_64", disk = { encryption = "customer_key", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }, warm_pool = { min_size = 1, max_prepared = 3 } }
      own     = { instance_types = ["m7g.large"], image_id = "ami-0aaaaaaaaaaaaaaa1", user_data = "join", disk = { encryption = "aws_key", device_name = "/dev/sda1" } }
      windows = { instance_types = ["m7i.large"], ami_type = "WINDOWS_CORE_2025_x86_64", release_version = "1.36-2026.12.01" }
    }
    addons = {
      s3                   = { buckets = { uploads = { arn = "arn:aws:s3:::uploads", prefix = "app/", write = true, kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }, public = { arn = "arn:aws:s3:::public" } } }
      efs                  = { file_system_arns = ["arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0"] }
      fsx                  = { file_system_arns = ["arn:aws:fsx:us-east-1:111122223333:file-system/fs-0123456789abcdef1"] }
      private_ca           = { certificate_authority_arns = ["arn:aws:acm-pca:us-east-1:111122223333:certificate-authority/1"] }
      cert_manager         = {}
      adot                 = { service_accounts = ["collector"], managed_policy_arns = ["arn:aws:iam::aws:policy/AmazonPrometheusRemoteWriteAccess"] }
      cloudwatch           = {}
      network_flow_monitor = {}
      secrets_store        = {}
      instance_store       = {}
      guardduty            = {}
      sriov_metrics        = {}
      metrics_server       = { version = "latest" }
      kube-state-metrics   = { version = "v2.0.0-eksbuild.1" }
      snapshot_controller  = { enabled = false }
      ebs                  = { kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"], configuration = "{\"controller\":{\"replicaCount\":3}}" }
    }
    apps = {
      checkout = { namespace = "shop", service_account = "checkout", secret_arns = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:a"], parameter_arns = ["arn:aws:ssm:us-east-1:111122223333:parameter/shop/a"], kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] }
      own      = { namespace = "shop", service_account = "own", role = { arn = "arn:aws:iam::111122223333:role/own" } }
    }
    cluster_autoscaler = null
    capabilities = {
      argocd = { identity_center_arn = "arn:aws:sso:::instance/ssoins-0123456789abcdef", admins = { groups = ["g1"], users = ["u1"] }, viewers = { groups = ["g2"] }, vpc_endpoint_ids = ["vpce-1"] }
      ack    = { managed_policy_arns = ["arn:aws:iam::aws:policy/AmazonS3FullAccess"], inline_policies = { more = "{}" } }
      kro    = {}
    }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_eks_cluster.this.upgrade_policy[0].support_type == "EXTENDED" && aws_eks_cluster.this.zonal_shift_config[0].enabled && !aws_eks_cluster.this.deletion_protection && aws_eks_cluster.this.control_plane_scaling_config[0].tier == "tier-xl" && aws_eks_cluster.this.kubernetes_network_config[0].service_ipv4_cidr == "10.100.0.0/16"
    error_message = "The cluster settings must reach the cluster."
  }

  assert {
    condition     = aws_eks_cluster.this.kube_api_server_config[0].event_ttl == "30m" && aws_eks_cluster.this.kube_api_server_config[0].service_node_port_range[0].max_port == 31000 && aws_eks_cluster.this.kube_controller_manager_config[0].pod_gc_controller_config[0].terminated_pod_gc_threshold == 10000 && aws_eks_cluster.this.kube_scheduler_config[0].node_resources_fit[0].scoring_strategy[0].type == "MostAllocated"
    error_message = "The control plane settings must reach the cluster."
  }

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_public_access && aws_eks_cluster.this.vpc_config[0].public_access_cidrs == toset(["203.0.113.0/24"]) && aws_vpc_security_group_ingress_rule.api_cidr["vpn"].cidr_ipv4 == "10.200.0.0/16" && aws_vpc_security_group_ingress_rule.api_group["pipeline"].referenced_security_group_id == "sg-0a1b2c3d4e5f60002"
    error_message = "The API must be open only for the named ranges and groups."
  }

  assert {
    condition     = aws_eks_cluster.this.enabled_cluster_log_types == toset(["audit"]) && length(module.log_group) == 1
    error_message = "The chosen logs must be on."
  }

  assert {
    condition     = jsonencode(keys(aws_eks_access_policy_association.this)) == jsonencode(["admins/cluster_admin", "team/edit", "team/view"]) && aws_eks_access_policy_association.this["team/edit"].access_scope[0].type == "namespace" && aws_eks_access_policy_association.this["team/edit"].access_scope[0].namespaces == toset(["shop", "cart"])
    error_message = "A team must be limited to its namespaces."
  }

  assert {
    condition     = aws_eks_identity_provider_config.this[0].oidc[0].groups_claim == "groups"
    error_message = "The other login must be set."
  }

  assert {
    condition     = aws_eks_node_group.this["main"].capacity_type == "SPOT" && aws_eks_node_group.this["main"].ami_type == "AL2023_x86_64_STANDARD" && jsonencode(aws_eks_node_group.this["main"].instance_types) == jsonencode(["m7i.large", "m7a.large"]) && aws_launch_template.node["main"].instance_type == null && aws_eks_node_group.this["main"].release_version == "1.36.1-20261220" && aws_eks_node_group.this["main"].scaling_config[0].desired_size == 3 && one(aws_eks_node_group.this["main"].taint[*].effect) == "NO_SCHEDULE" && !aws_eks_node_group.this["main"].node_repair_config[0].enabled
    error_message = "The node group must have its settings."
  }

  assert {
    condition     = aws_launch_template.node["main"].metadata_options[0].http_tokens == "optional" && aws_launch_template.node["main"].metadata_options[0].http_put_response_hop_limit == 2 && aws_launch_template.node["main"].block_device_mappings[0].ebs[0].encrypted == "false" && aws_launch_template.node["main"].block_device_mappings[0].ebs[0].throughput == 250 && aws_launch_template.node["main"].key_name == "ops" && length(aws_launch_template.node["main"].vpc_security_group_ids) == 2
    error_message = "A group may change IMDS, encryption and security groups."
  }

  assert {
    condition     = length(aws_launch_template.node["bottle"].block_device_mappings) == 2 && aws_launch_template.node["bottle"].block_device_mappings[1].device_name == "/dev/xvdb" && aws_launch_template.node["bottle"].block_device_mappings[1].ebs[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" && aws_eks_node_group.this["bottle"].warm_pool_config[0].max_group_prepared_capacity == 3
    error_message = "Bottlerocket has two disks, with an own key here."
  }

  assert {
    condition     = aws_launch_template.node["own"].image_id == "ami-0aaaaaaaaaaaaaaa1" && aws_launch_template.node["own"].block_device_mappings[0].device_name == "/dev/sda1" && aws_launch_template.node["own"].block_device_mappings[0].ebs[0].encrypted == "true" && aws_launch_template.node["windows"].block_device_mappings[0].device_name == "/dev/sda1" && aws_eks_node_group.this["windows"].release_version == "1.36-2026.12.01"
    error_message = "Own images and Windows must work."
  }

  assert {
    condition     = aws_launch_template.node["windows"].block_device_mappings[0].ebs[0].volume_size == 50 && aws_launch_template.node["bottle"].block_device_mappings[1].ebs[0].volume_size == 20
    error_message = "Windows takes 50 GiB, and the disk for containers of Bottlerocket 20."
  }

  assert {
    condition     = jsonencode(local.cluster_policies) == jsonencode(["arn:aws:iam::aws:policy/AmazonEKSClusterPolicy", "arn:aws:iam::aws:policy/AmazonEKSVPCResourceController"])
    error_message = "With Windows the cluster role must give addresses to the pods."
  }

  assert {
    condition     = jsonencode(keys(aws_eks_addon.last)) == jsonencode(["adot", "private_ca"]) && !contains(keys(aws_eks_addon.main), "snapshot_controller") && aws_eks_addon.main["kube-state-metrics"].addon_version == "v2.0.0-eksbuild.1" && data.aws_eks_addon_version.this["metrics_server"].most_recent
    error_message = "Add-ons can be added, switched off and pinned, and those after cert-manager come last."
  }

  assert {
    condition     = jsonencode(keys(local.addon_roles)) == jsonencode(["adot", "cloudwatch", "ebs", "efs", "fsx", "network_flow_monitor", "private_ca", "s3", "vpc_cni"])
    error_message = "Each add-on with rights has its own role."
  }

  assert {
    condition     = jsondecode(aws_eks_addon.main["ebs"].configuration_values) == { controller = { k8sTagClusterId = "shop-prod-main", replicaCount = 3 }, node = { hostNetwork = true } }
    error_message = "Own settings must be merged with the needed ones."
  }

  assert {
    condition     = length([for statement in jsondecode(local.addon_policy_documents.s3).Statement : statement if contains(statement.Resource, "*")]) == 0 && jsonencode(distinct(flatten(jsondecode(local.addon_policy_documents.s3).Statement[*].Resource))) == jsonencode(["arn:aws:s3:::public", "arn:aws:s3:::public/*", "arn:aws:s3:::uploads", "arn:aws:s3:::uploads/app/*", "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"])
    error_message = "S3 must reach only the named buckets and folders."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(local.addon_policy_documents.s3).Statement : statement.Action if contains(statement.Resource, "arn:aws:s3:::public/*")]) == jsonencode([["s3:GetObject"]]) && jsonencode([for statement in jsondecode(local.addon_policy_documents.s3).Statement : statement.Condition.StringLike["s3:prefix"] if contains(statement.Resource, "arn:aws:s3:::uploads")]) == jsonencode([["app/*"]])
    error_message = "Reading only must be the default, and the list must stay in the folder."
  }

  assert {
    condition     = alltrue([for statement in jsondecode(local.addon_policy_documents.efs).Statement : contains(["FindFileSystems", "TagNewAccessPoints", "DeleteOwnAccessPoints"], statement.Sid) || jsonencode(statement.Resource) == jsonencode(["arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0"])]) && jsondecode(local.addon_policy_documents.fsx).Statement[1].Resource[0] == "arn:aws:fsx:us-east-1:111122223333:file-system/fs-0123456789abcdef1" && jsondecode(local.addon_policy_documents.private_ca).Statement[0].Resource[0] == "arn:aws:acm-pca:us-east-1:111122223333:certificate-authority/1"
    error_message = "File systems and CAs must be limited to the named ones."
  }

  assert {
    condition     = jsonencode(keys(module.app_role)) == jsonencode(["checkout"]) && jsonencode(keys(local.app_statements["checkout"])) == jsonencode(["ReadParameters", "ReadSecrets", "ReadWithKeys"]) && aws_eks_pod_identity_association.app["own"].role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "An app must read only its secrets, and may bring its role."
  }

  assert {
    condition     = length(aws_eks_pod_identity_association.autoscaler) == 0 && one(aws_eks_fargate_profile.this["reports"].selector[*].namespace) == "reports"
    error_message = "The autoscaler can be off, and Fargate on."
  }

  assert {
    condition     = jsonencode(keys(aws_eks_capability.this)) == jsonencode(["ack", "argocd", "kro"]) && length(aws_eks_capability.this["argocd"].configuration[0].argo_cd[0].rbac_role_mapping) == 2 && length(aws_iam_role_policy_attachment.capability) == 1 && length(aws_iam_role_policy.capability) == 1 && contains(jsondecode(aws_iam_role.capability["kro"].assume_role_policy).Statement[0].Action, "sts:TagSession")
    error_message = "The capabilities must have their people and roles."
  }

  assert {
    condition     = aws_backup_selection.this[0].plan_id == "plan" && jsonencode(keys(module.alarms.alarm_arns)) == jsonencode(["api_errors", "database_size", "scheduler_errors", "waiting_pods"]) && local.alarms["api_errors"].threshold == 10 && local.alarms["database_size"].threshold == 12000000000
    error_message = "Backup and alarms must be set."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern) == { source = ["aws.eks"], detail-type = ["EKS Managed Update Failed", "EKS Cluster Update Failed"], resources = ["arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main"] } && aws_cloudwatch_event_rule.alert["quiet"].state == "DISABLED"
    error_message = "Messages must be about this cluster."
  }
}

run "aws_key_and_ipv6" {
  state_key = "ipv6"
  command   = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    ip_family   = "ipv6"
    node_role   = { arn = "arn:aws:iam::111122223333:role/nodes" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = length(aws_eks_cluster.this.encryption_config) == 0 && aws_launch_template.node["main"].block_device_mappings[0].ebs[0].encrypted == "true" && length(local.addon_roles["ebs"].inline) == 0
    error_message = "Keys of AWS must need no rights on a key."
  }

  assert {
    condition     = length(local.addon_roles["vpc_cni"].managed) == 0 && jsondecode(local.addon_policy_documents.vpc_cni).Statement[0].Action[0] == "ec2:AssignIpv6Addresses"
    error_message = "IPv6 needs other rights for the network."
  }

  assert {
    condition     = length(module.node_role) == 0 && aws_eks_node_group.this["main"].node_role_arn == "arn:aws:iam::111122223333:role/nodes"
    error_message = "The own role of the nodes must be used."
  }
}

run "large_tier_has_a_larger_database" {
  state_key = "limits"
  command   = plan

  variables {
    control_plane = { tier = "tier-4xl" }
    alarms        = { create = true }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = local.alarms["database_size"].threshold == 18000000000
    error_message = "From 1.34 on the database of this tier holds 24 GB."
  }
}

run "large_tier_of_an_older_version" {
  state_key = "limits"
  command   = plan

  variables {
    kubernetes_version = "1.33"
    control_plane      = { tier = "tier-8xl" }
    alarms             = { create = true }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = local.alarms["database_size"].threshold == 12000000000
    error_message = "Before 1.34 the database of every tier holds 16 GB."
  }
}

run "default_of_finished_pods" {
  state_key = "limits"
  command   = plan

  variables {
    control_plane = { finished_pods = 12500 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_eks_cluster.this.kube_controller_manager_config[0].pod_gc_controller_config[0].terminated_pod_gc_threshold == 12500
    error_message = "The default must be possible with every tier, to go back to standard."
  }
}

run "more_nodes" {
  command   = apply
  state_key = "more_nodes"

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], min_size = 3 } }
  }

  assert {
    condition     = aws_eks_node_group.this["main"].scaling_config[0].min_size == 3 && aws_eks_node_group.this["main"].scaling_config[0].desired_size == 3
    error_message = "More nodes when asked for."
  }
}

run "refuses_iops_above_the_default_size" {
  command = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], disk = { iops = 16000 } } }
  }

  expect_failures = [var.node_groups]
}

run "fast_disk" {
  state_key = "limits"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], disk = { size = 20, iops = 8000, throughput = 2000 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_launch_template.node["main"].block_device_mappings[0].ebs[0].throughput == 2000
    error_message = "The fastest disk of AWS must be possible."
  }
}

run "extended_version_needs_the_switch" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.extended
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [data.aws_eks_cluster_versions.this]
}

run "extended_version_with_the_switch" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.extended
  }

  variables {
    extended_support = true
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_eks_cluster.this.version == "1.36"
    error_message = "A version in extended support must work with the switch."
  }
}

run "refuses_bad_application" {
  state_key = "refuse"
  command   = plan

  variables {
    application = "a b"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.application]
}

run "refuses_bad_environment" {
  state_key = "refuse"
  command   = plan

  variables {
    environment = "production"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.environment]
}

run "refuses_bad_name" {
  state_key = "refuse"
  command   = plan

  variables {
    name = "a b"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.name]
}

run "refuses_long_name" {
  state_key = "refuse"
  command   = plan

  variables {
    name = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.name]
}

run "refuses_too_many_tags" {
  state_key = "refuse"
  command   = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.tags]
}

run "refuses_reserved_tags" {
  state_key = "refuse"
  command   = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.tags]
}

run "refuses_bad_version" {
  state_key = "refuse"
  command   = plan

  variables {
    kubernetes_version = "latest"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.kubernetes_version]
}

run "refuses_one_subnet" {
  state_key = "refuse"
  command   = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001"]
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.subnet_ids]
}

run "refuses_bad_security_group" {
  state_key = "refuse"
  command   = plan

  variables {
    security_group_ids = ["x"]
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.security_group_ids]
}

run "refuses_bad_ip_family" {
  state_key = "refuse"
  command   = plan

  variables {
    ip_family = "x"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.ip_family]
}

run "refuses_public_service_range" {
  state_key = "refuse"
  command   = plan

  variables {
    service_cidr = "8.8.0.0/16"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.service_cidr]
}

run "refuses_service_range_with_ipv6" {
  state_key = "refuse"
  command   = plan

  variables {
    service_cidr = "10.100.0.0/16"
    ip_family    = "ipv6"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.service_cidr]
}

run "refuses_bad_api_range" {
  state_key = "refuse"
  command   = plan

  variables {
    api = { from_cidrs = { a = "x" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.api]
}

run "refuses_bad_api_group" {
  state_key = "refuse"
  command   = plan

  variables {
    api = { from_security_groups = { a = "x" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.api]
}

run "refuses_public_without_ranges" {
  state_key = "refuse"
  command   = plan

  variables {
    api = { public = true }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.api]
}

run "refuses_no_encryption" {
  state_key = "refuse"
  command   = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.encryption]
}

run "refuses_key_alias" {
  state_key = "refuse"
  command   = plan

  variables {
    kms_key_arn = "alias/x"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_missing_key" {
  state_key = "refuse"
  command   = plan

  variables {
    kms_key_arn = null
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_bad_tier" {
  state_key = "refuse"
  command   = plan

  variables {
    control_plane = { tier = "x" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.control_plane]
}

run "refuses_bad_event_ttl" {
  state_key = "refuse"
  command   = plan

  variables {
    control_plane = { event_ttl = "2h" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.control_plane]
}

run "refuses_bad_node_ports" {
  state_key = "refuse"
  command   = plan

  variables {
    control_plane = { node_ports = { from = 1, to = 2 } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.control_plane]
}

run "refuses_bad_finished_pods" {
  state_key = "refuse"
  command   = plan

  variables {
    control_plane = { finished_pods = 99999 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.control_plane]
}

run "refuses_too_few_finished_pods" {
  state_key = "refuse"
  command   = plan

  variables {
    control_plane = { tier = "tier-xl", finished_pods = 1000 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.control_plane]
}

run "refuses_finished_pods_with_the_standard_tier" {
  state_key = "refuse"
  command   = plan

  variables {
    control_plane = { finished_pods = 11000 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.control_plane]
}

run "refuses_bad_log_type" {
  state_key = "refuse"
  command   = plan

  variables {
    logs = { types = ["x"] }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.logs]
}

run "refuses_bad_retention" {
  state_key = "refuse"
  command   = plan

  variables {
    logs = { retention_in_days = 2 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.logs]
}

run "refuses_nobody" {
  state_key = "refuse"
  command   = plan

  variables {
    access = {}
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.access]
}

run "refuses_bad_principal" {
  state_key = "refuse"
  command   = plan

  variables {
    access = { a = { principal_arn = "x", permissions = { view = [] } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.access]
}

run "refuses_unknown_permission" {
  state_key = "refuse"
  command   = plan

  variables {
    access = { a = { principal_arn = "arn:aws:iam::111122223333:role/a", permissions = { root = [] } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.access]
}

run "refuses_system_group" {
  state_key = "refuse"
  command   = plan

  variables {
    access = { a = { principal_arn = "arn:aws:iam::111122223333:role/a", kubernetes_groups = ["system:masters"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.access]
}

run "refuses_plain_issuer" {
  state_key = "refuse"
  command   = plan

  variables {
    oidc_provider = { name = "a", issuer_url = "http://a", client_id = "a" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.oidc_provider]
}

run "refuses_no_node_group" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = {}
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_bad_type" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["x"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_min_above_max" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], min_size = 9 } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_amazon_linux_2" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], ami_type = "AL2_x86_64" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_image_without_user_data" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], image_id = "ami-0aaaaaaaaaaaaaaa1" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_newest_bottlerocket" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], newest_image = true, ami_type = "BOTTLEROCKET_ARM_64" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_bad_taint" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], taints = [{ key = "a", effect = "x" }] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_old_disk" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], disk = { type = "gp2" } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_throughput_above_a_quarter_of_iops" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], disk = { throughput = 1000 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_too_many_iops_for_the_size" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], disk = { size = 20, iops = 12000 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_disk_key_without_customer_key" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], disk = { encryption = "aws_key", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_bad_hop_limit" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], metadata = { hop_limit = 0 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_bad_update_percent" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], update_percent = 0 } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_warm_pool_with_spot" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], spot = true, warm_pool = {} } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_warm_pool_with_own_image" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], image_id = "ami-0aaaaaaaaaaaaaaa1", user_data = "join", warm_pool = {} } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_hibernated_bottlerocket" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], ami_type = "BOTTLEROCKET_ARM_64", warm_pool = { state = "HIBERNATED" } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_reused_bottlerocket" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], ami_type = "BOTTLEROCKET_ARM_64", warm_pool = { reuse = true } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_node_role_with_policies" {
  state_key = "refuse"
  command   = plan

  variables {
    node_role = { arn = "arn:aws:iam::111122223333:role/a", managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_role]
}

run "refuses_unknown_addon" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { foo = {} }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_eks_name_of_known_addon" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { vpc-cni = {} }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_bad_addon_version" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { ebs = { version = "1" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_bad_configuration" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { ebs = { configuration = "x" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_s3_without_buckets" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { s3 = {} }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_bad_bucket" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { s3 = { buckets = { a = { arn = "arn:aws:s3:::uploads", prefix = "app" } } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_efs_without_file_systems" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { efs = {} }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_fsx_with_efs" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { fsx = { file_system_arns = ["arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_private_ca_without_ca" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { private_ca = {}, cert_manager = {} }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_keys_for_other_addon" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { coredns = { kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_adot_without_cert_manager" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { adot = {} }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_no_pod_identity" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { pod_identity_agent = { enabled = false } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_rights_for_nobody" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { coredns = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_bad_app_label" {
  state_key = "refuse"
  command   = plan

  variables {
    apps = { A = { namespace = "a", service_account = "a", managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.apps]
}

run "refuses_same_account_twice" {
  state_key = "refuse"
  command   = plan

  variables {
    apps = { a = { namespace = "a", service_account = "a", managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }, b = { namespace = "a", service_account = "a", managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.apps]
}

run "refuses_app_without_rights" {
  state_key = "refuse"
  command   = plan

  variables {
    apps = { a = { namespace = "a", service_account = "a" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.apps]
}

run "refuses_bad_secret" {
  state_key = "refuse"
  command   = plan

  variables {
    apps = { a = { namespace = "a", service_account = "a", secret_arns = ["x"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.apps]
}

run "refuses_fargate_without_selector" {
  state_key = "refuse"
  command   = plan

  variables {
    fargate_profiles = { a = { selectors = [] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.fargate_profiles]
}

run "refuses_argocd_without_admin" {
  state_key = "refuse"
  command   = plan

  variables {
    capabilities = { argocd = { identity_center_arn = "arn:aws:sso:::instance/ssoins-0123456789abcdef" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.capabilities]
}

run "refuses_ack_without_rights" {
  state_key = "refuse"
  command   = plan

  variables {
    capabilities = { ack = {} }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.capabilities]
}

run "refuses_bad_boundary" {
  state_key = "refuse"
  command   = plan

  variables {
    permissions_boundary_arn = "x"
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "refuses_bad_backup" {
  state_key = "refuse"
  command   = plan

  variables {
    backup = { plan_id = "", role_arn = "x" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.backup]
}

run "refuses_bad_alarm_topic" {
  state_key = "refuse"
  command   = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.alarms]
}

run "refuses_unknown_alarm" {
  state_key = "refuse"
  command   = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.alarms]
}

run "refuses_zero_threshold" {
  state_key = "refuse"
  command   = plan

  variables {
    alarms = { thresholds = { api_errors = 0 } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.alarms]
}

run "refuses_bad_alert_label" {
  state_key = "refuse"
  command   = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.alerts]
}

run "refuses_fifo_topic" {
  state_key = "refuse"
  command   = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops.fifo" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.alerts]
}

run "refuses_unknown_event" {
  state_key = "refuse"
  command   = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", events = ["x"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.alerts]
}

run "refuses_disabled_key" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.key_disabled
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_with_wrong_spec" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.key_wrong_spec
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_another_region" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.key_other_region
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_one_zone" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this
    values = { availability_zone = "us-east-1a" }
  }

  expect_failures = [aws_eks_cluster.this]
}

run "settings_that_few_need" {
  state_key = "few"
  command   = apply

  variables {
    control_plane = { tier = "tier-xl", pod_scaling_interval = "10s", force_update = true, own_egress = true }
    api           = { from_prefix_lists = { offices = "pl-0a1b2c3d4e5f60001" } }
    addons        = { metrics_server = { namespace = "metrics", preserve = true }, cert_manager = { namespace = "certs" }, adot = { namespace = "adot", preserve = true }, kube_proxy = { preserve = true } }
    apps          = { checkout = { namespace = "shop", service_account = "checkout", role = { arn = "arn:aws:iam::111122223333:role/own" }, session_tags = false }, cart = { namespace = "shop", service_account = "cart", role = { arn = "arn:aws:iam::111122223333:role/own" } } }
    node_groups = {
      main = {
        instance_types       = ["m7i-flex.large"], update_count = 1, update_strategy = "MINIMAL"
        repair_settings      = { parallel_count = 1, stop_above_percent = 40, rules = [{ condition = "AcceleratedHardwareReady", reason = "NvidiaXID79Error", wait_minutes = 10, action = "Reboot" }] }
        capacity_reservation = { id = "cr-0a1b2c3d4e5f60001" }
        placement            = { group_name = "close" }
        cpu                  = { cores = 1, threads_per_core = 1, nested_virtualization = true }
      }
      burst  = { instance_types = ["t4g.medium"], cpu_credits = "standard", placement = { tenancy = "dedicated" }, repair_settings = { parallel_percent = 10, stop_above_count = 3 } }
      bottle = { instance_types = ["m7g.large"], ami_type = "BOTTLEROCKET_ARM_64", disk = { snapshot_id = "snap-0a1b2c3d4e5f60001" }, capacity_reservation = { resource_group_arn = "arn:aws:resource-groups:us-east-1:111122223333:group/gpu" } }
    }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_eks_cluster.this.kube_controller_manager_config[0].horizontal_pod_autoscaler_controller_config[0].horizontal_pod_autoscaler_sync_period == "10s" && length(aws_eks_cluster.this.kube_controller_manager_config[0].pod_gc_controller_config) == 0 && aws_eks_cluster.this.force_update_version && aws_eks_cluster.this.vpc_config[0].control_plane_egress_mode == "CUSTOMER_ROUTED"
    error_message = "The control plane settings must reach the cluster."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.api_prefix_list["offices"].prefix_list_id == "pl-0a1b2c3d4e5f60001" && aws_vpc_security_group_ingress_rule.api_prefix_list["offices"].from_port == 443
    error_message = "A prefix list must reach the API."
  }

  assert {
    condition     = aws_eks_addon.main["metrics_server"].namespace_config[0].namespace == "metrics" && aws_eks_addon.main["metrics_server"].preserve && aws_eks_addon.last["adot"].namespace_config[0].namespace == "adot" && aws_eks_addon.last["adot"].preserve && aws_eks_addon.first["kube_proxy"].preserve && aws_eks_addon.first["vpc_cni"].preserve == null && length(aws_eks_addon.first["vpc_cni"].namespace_config) == 0
    error_message = "An add-on can have another namespace, and its software can stay."
  }

  assert {
    condition     = aws_eks_pod_identity_association.app["checkout"].disable_session_tags && !aws_eks_pod_identity_association.app["cart"].disable_session_tags
    error_message = "The session tags must be on until an app switches them off."
  }

  assert {
    condition     = aws_eks_node_group.this["main"].update_config[0].max_unavailable == 1 && aws_eks_node_group.this["main"].update_config[0].max_unavailable_percentage == null && aws_eks_node_group.this["main"].update_config[0].update_strategy == "MINIMAL" && aws_eks_node_group.this["burst"].update_config[0].update_strategy == null
    error_message = "The update settings must reach the group."
  }

  assert {
    condition     = aws_eks_node_group.this["main"].node_repair_config[0].max_parallel_nodes_repaired_count == 1 && aws_eks_node_group.this["main"].node_repair_config[0].max_unhealthy_node_threshold_percentage == 40 && aws_eks_node_group.this["burst"].node_repair_config[0].max_parallel_nodes_repaired_percentage == 10 && aws_eks_node_group.this["burst"].node_repair_config[0].max_unhealthy_node_threshold_count == 3
    error_message = "The limits of the repair must reach the group."
  }

  assert {
    condition     = aws_eks_node_group.this["main"].node_repair_config[0].node_repair_config_overrides[0].node_monitoring_condition == "AcceleratedHardwareReady" && aws_eks_node_group.this["main"].node_repair_config[0].node_repair_config_overrides[0].node_unhealthy_reason == "NvidiaXID79Error" && aws_eks_node_group.this["main"].node_repair_config[0].node_repair_config_overrides[0].min_repair_wait_time_mins == 10 && aws_eks_node_group.this["main"].node_repair_config[0].node_repair_config_overrides[0].repair_action == "Reboot"
    error_message = "The rules of the repair must reach the group."
  }

  assert {
    condition     = aws_launch_template.node["main"].capacity_reservation_specification[0].capacity_reservation_target[0].capacity_reservation_id == "cr-0a1b2c3d4e5f60001" && aws_launch_template.node["bottle"].capacity_reservation_specification[0].capacity_reservation_target[0].capacity_reservation_resource_group_arn == "arn:aws:resource-groups:us-east-1:111122223333:group/gpu" && length(aws_launch_template.node["burst"].capacity_reservation_specification) == 0
    error_message = "The reserved room must reach the template."
  }

  assert {
    condition     = aws_launch_template.node["main"].placement[0].group_name == "close" && aws_launch_template.node["main"].placement[0].tenancy == "default" && aws_launch_template.node["burst"].placement[0].tenancy == "dedicated" && length(aws_launch_template.node["bottle"].placement) == 0
    error_message = "The place of the servers must reach the template."
  }

  assert {
    condition     = aws_launch_template.node["main"].cpu_options[0].core_count == 1 && aws_launch_template.node["main"].cpu_options[0].threads_per_core == 1 && aws_launch_template.node["main"].cpu_options[0].nested_virtualization == "enabled" && length(aws_launch_template.node["burst"].cpu_options) == 0 && aws_launch_template.node["burst"].credit_specification[0].cpu_credits == "standard" && length(aws_launch_template.node["main"].credit_specification) == 0
    error_message = "The settings of the CPU must reach the template."
  }

  assert {
    condition     = aws_launch_template.node["bottle"].block_device_mappings[1].ebs[0].snapshot_id == "snap-0a1b2c3d4e5f60001" && aws_launch_template.node["bottle"].block_device_mappings[0].ebs[0].snapshot_id == null
    error_message = "Only the disk for containers may start from the snapshot."
  }
}

run "own_egress_cannot_go_back" {
  state_key = "few"
  command   = plan

  variables {
    control_plane = { own_egress = false }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [aws_eks_cluster.this]
}

run "ipv6_ranges_of_an_ipv6_cluster" {
  state_key = "limits"
  command   = plan

  variables {
    ip_family = "ipv6"
    api       = { from_cidrs = { vpn = "2001:db8::/32", office = "10.1.0.0/16" }, public = true, public_cidrs = ["2001:db8:1::/48"] }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.api_cidr["vpn"].cidr_ipv6 == "2001:db8::/32" && aws_vpc_security_group_ingress_rule.api_cidr["vpn"].cidr_ipv4 == null && aws_vpc_security_group_ingress_rule.api_cidr["office"].cidr_ipv4 == "10.1.0.0/16" && aws_vpc_security_group_ingress_rule.api_cidr["office"].cidr_ipv6 == null
    error_message = "Each range must be in its own field."
  }
}

run "refuses_ipv6_range_with_ipv4" {
  state_key = "refuse"
  command   = plan

  variables {
    api = { from_cidrs = { vpn = "2001:db8::/32" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.api]
}

run "refuses_bad_prefix_list" {
  state_key = "refuse"
  command   = plan

  variables {
    api = { from_prefix_lists = { vpn = "x" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.api]
}

run "refuses_pod_scaling_interval_of_standard_tier" {
  state_key = "refuse"
  command   = plan

  variables {
    control_plane = { pod_scaling_interval = "10s" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.control_plane]
}

run "refuses_long_pod_scaling_interval" {
  state_key = "refuse"
  command   = plan

  variables {
    control_plane = { tier = "tier-xl", pod_scaling_interval = "16s" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.control_plane]
}

run "refuses_bad_addon_namespace" {
  state_key = "refuse"
  command   = plan

  variables {
    addons = { metrics_server = { namespace = "A" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.addons]
}

run "refuses_update_count_of_zero" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], update_count = 0 } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_bad_update_strategy" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], update_strategy = "FAST" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_repair_with_count_and_percent" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], repair_settings = { parallel_count = 1, parallel_percent = 1 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_repair_settings_without_repair" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], repair = false, repair_settings = { stop_above_count = 1 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_repair_percent_above_100" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], repair_settings = { stop_above_percent = 101 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_unknown_repair_action" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], repair_settings = { rules = [{ condition = "Ready", reason = "x", wait_minutes = 10, action = "Wait" }] } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_a_short_repair_wait" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], repair_settings = { rules = [{ condition = "Ready", reason = "x", wait_minutes = 5, action = "Reboot" }] } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_a_uneven_repair_wait" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], repair_settings = { rules = [{ condition = "Ready", reason = "x", wait_minutes = 15, action = "Reboot" }] } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_a_long_repair_wait" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], repair_settings = { rules = [{ condition = "Ready", reason = "x", wait_minutes = 130, action = "Reboot" }] } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_nested_virtualization_on_old_intel" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m6i.large"], cpu = { nested_virtualization = true } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_two_capacity_reservations" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], capacity_reservation = { id = "cr-0a1b2c3d4e5f60001", resource_group_arn = "arn:aws:resource-groups:us-east-1:111122223333:group/gpu" } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_capacity_reservation_with_spot" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], spot = true, capacity_reservation = { id = "cr-0a1b2c3d4e5f60001" } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_cores_without_threads" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], cpu = { cores = 1 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_cores_with_several_types" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large", "m8g.large"], cpu = { cores = 1, threads_per_core = 1 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_nested_virtualization_on_arm" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], cpu = { nested_virtualization = true } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_cpu_credits_without_t_type" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], cpu_credits = "standard" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_empty_placement" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], placement = {} } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}

run "refuses_snapshot_without_bottlerocket" {
  state_key = "refuse"
  command   = plan

  variables {
    node_groups = { main = { instance_types = ["m7g.large"], disk = { snapshot_id = "snap-0a1b2c3d4e5f60001" } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.node_groups]
}
