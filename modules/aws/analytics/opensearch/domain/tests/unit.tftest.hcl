variables {
  application        = "shop"
  environment        = "dev"
  name               = "main"
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  admin_role_arn     = "arn:aws:iam::111122223333:role/admin"
  subnets            = { eu-west-1a = "subnet-0123456789abcdef0", eu-west-1b = "subnet-0123456789abcdef1", eu-west-1c = "subnet-0123456789abcdef2" }
  security_group_ids = ["sg-0123456789abcdef0"]
}

mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_opensearch_domain" {
    defaults = { arn = "arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main", domain_id = "111122223333/shop-dev-main", endpoint = "vpc-main.eu-west-1.es.amazonaws.com", endpoint_v2 = "vpc-main.aos.eu-west-1.on.aws", dashboard_endpoint = "vpc-main.eu-west-1.es.amazonaws.com/_dashboards", dashboard_endpoint_v2 = "vpc-main.aos.eu-west-1.on.aws/_dashboards" }
  }

  mock_resource "aws_opensearch_package" {
    defaults = { id = "F111111111" }
  }

  mock_resource "aws_opensearch_package_association" {
    defaults = { reference_path = "analyzers/F111111111" }
  }

  mock_resource "aws_opensearch_vpc_endpoint" {
    defaults = { endpoint = "vpce-main.eu-west-1.es.amazonaws.com" }
  }

  mock_resource "aws_opensearch_outbound_connection" {
    defaults = { id = "a1b2c3d4-5678-90ab-cdef-111122223333" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_opensearch_domain.this.domain_name == "shop-dev-main" && aws_opensearch_domain.this.engine_version == "OpenSearch_3.9" && aws_opensearch_domain.this.ip_address_type == "ipv4"
    error_message = "The newest version, with the name of the inputs."
  }

  assert {
    condition     = jsonencode(aws_opensearch_domain.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].instance_type == "m7g.medium.search" && aws_opensearch_domain.this.cluster_config[0].instance_count == 1 && !aws_opensearch_domain.this.cluster_config[0].zone_awareness_enabled && length(aws_opensearch_domain.this.cluster_config[0].zone_awareness_config) == 0 && jsonencode(aws_opensearch_domain.this.vpc_options[0].subnet_ids) == jsonencode(["subnet-0123456789abcdef0"]) && !aws_opensearch_domain.this.cluster_config[0].dedicated_master_enabled && !aws_opensearch_domain.this.cluster_config[0].warm_enabled && !aws_opensearch_domain.this.cluster_config[0].multi_az_with_standby_enabled && length(aws_opensearch_domain.this.cluster_config[0].node_options) == 0
    error_message = "One small server in one zone."
  }

  assert {
    condition     = aws_opensearch_domain.this.ebs_options[0].ebs_enabled && aws_opensearch_domain.this.ebs_options[0].volume_type == "gp3" && aws_opensearch_domain.this.ebs_options[0].volume_size == 10 && aws_opensearch_domain.this.ebs_options[0].iops == 3000 && aws_opensearch_domain.this.ebs_options[0].throughput == 125
    error_message = "The smallest gp3 disk, with the free speed."
  }

  assert {
    condition     = aws_opensearch_domain.this.encrypt_at_rest[0].enabled && aws_opensearch_domain.this.encrypt_at_rest[0].kms_key_id == var.kms_key_arn && aws_opensearch_domain.this.node_to_node_encryption[0].enabled && aws_opensearch_domain.this.domain_endpoint_options[0].enforce_https && aws_opensearch_domain.this.domain_endpoint_options[0].tls_security_policy == "Policy-Min-TLS-1-2-PFS-2023-10" && !aws_opensearch_domain.this.domain_endpoint_options[0].custom_endpoint_enabled
    error_message = "Everything is encrypted."
  }

  assert {
    condition     = aws_opensearch_domain.this.advanced_security_options[0].enabled && !aws_opensearch_domain.this.advanced_security_options[0].internal_user_database_enabled && aws_opensearch_domain.this.advanced_security_options[0].master_user_options[0].master_user_arn == "arn:aws:iam::111122223333:role/admin" && length(aws_opensearch_domain.this.advanced_security_options[0].jwt_options) == 0
    error_message = "Only the admin role has rights inside, and there is no password."
  }

  assert {
    condition     = length(aws_opensearch_domain.this.vpc_options[0].subnet_ids) == 1 && jsonencode(aws_opensearch_domain.this.vpc_options[0].security_group_ids) == jsonencode(["sg-0123456789abcdef0"])
    error_message = "The domain is private."
  }

  assert {
    condition     = jsonencode(jsondecode(local.access_policy).Statement) == jsonencode([{ Action = ["es:ESHttpDelete", "es:ESHttpGet", "es:ESHttpHead", "es:ESHttpPatch", "es:ESHttpPost", "es:ESHttpPut"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:role/admin"] }, Resource = ["arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main/*"], Sid = "Admin" }, { Action = ["es:ESCrossClusterGet"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:role/admin"] }, Resource = ["arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main"], Sid = "AdminOtherDomains" }])
    error_message = "Only the admin role gets in."
  }

  assert {
    condition     = aws_opensearch_domain.this.auto_tune_options[0].desired_state == "ENABLED" && aws_opensearch_domain.this.auto_tune_options[0].use_off_peak_window && aws_opensearch_domain.this.off_peak_window_options[0].off_peak_window[0].window_start_time[0].hours == 0 && aws_opensearch_domain.this.software_update_options[0].auto_software_update_enabled && aws_opensearch_domain.this.deployment_strategy_options[0].deployment_strategy == "Default"
    error_message = "AWS cares for the domain in the quiet hours."
  }

  assert {
    condition     = length(aws_opensearch_domain.this.log_publishing_options) + length(aws_opensearch_domain.this.cognito_options) + length(aws_opensearch_domain.this.identity_center_options) + length(aws_opensearch_domain_saml_options.this) + length(module.cognito_role) + length(aws_opensearch_package.this) + length(aws_opensearch_vpc_endpoint.this) + length(aws_opensearch_authorize_vpc_endpoint_access.this) + length(aws_opensearch_outbound_connection.this) + length(aws_opensearch_inbound_connection_accepter.this) + length(output.alarm_arns) + length(output.alert_rule_arns) + length(output.log_group_arns) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.id == "111122223333/shop-dev-main" && output.arn == "arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main" && output.name == "shop-dev-main" && output.endpoint == "vpc-main.eu-west-1.es.amazonaws.com" && output.dashboard_url == "https://vpc-main.eu-west-1.es.amazonaws.com/_dashboards"
    error_message = "The outputs must be there."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags                  = { Team = "x", Name = "y" }
    data_nodes            = { type = "or2.large.search", count = 6, disk_gib = 100, iops = 4000, mib_per_second = 250 }
    master_nodes          = { type = "m7g.large.search", count = 5 }
    coordinator_nodes     = { type = "c7g.large.search", count = 4 }
    warm_nodes            = { count = 3, cold = true }
    standby               = true
    ip_type               = "dualstack"
    tls_policy            = "Policy-Min-TLS-1-2-RFC9151-FIPS-2024-08"
    custom_domain         = { name = "search.example.com", certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/x" }
    clients               = { app = { principal_arns = ["arn:aws:iam::111122223333:role/app"], access = "write" }, partner-job = { principal_arns = ["arn:aws:iam::444455556666:role/job"] } }
    saml                  = { entity_id = "https://login.example.com", metadata_xml = "<EntityDescriptor/>", admin_group = "admins", group_attribute = "groups", user_attribute = "mail", session_minutes = 5 }
    jwt                   = { jwks_url = "https://login.example.com/jwks.json", user_claim = "name", roles_claim = "groups" }
    identity_center       = { instance_arn = "arn:aws:sso:::instance/ssoins-1234567890abcdef", user_name_from = "Email" }
    ai                    = { s3_vectors = true }
    maintenance           = { start_hour = 23, start_minute = 59, software_updates = false, save_capacity = true }
    advanced_options      = { "indices.fielddata.cache.size" = "20" }
    packages              = { words = { bucket = "files", key = "words.txt" }, tool = { bucket = "files", key = "tool.zip", type = "plugin" } }
    vpc_endpoints         = { office = { subnet_ids = ["subnet-0123456789abcdef9"], security_group_ids = ["sg-0123456789abcdef9"] } }
    vpc_endpoint_accounts = ["444455556666"]
    accept_connections    = { reports = "a1b2c3d4-5678" }
    logs                  = { create = true, types = ["errors", "slow_searches", "slow_writes", "audit"], retention_in_days = 7 }
    alarms                = { create = true, disabled = ["cpu"], thresholds = { memory = 90 } }

    connections = {
      near      = { domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/near" }
      neighbour = { domain_arn = "arn:aws:es:eu-west-1:444455556666:domain/neighbour" }
      far       = { domain_arn = "arn:aws:es:eu-central-1:444455556666:domain/far", skip_when_down = true }
    }

    alerts = {
      one = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:team", events = ["cluster"] }
      all = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:team", enabled = false }
    }
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].instance_type == "or2.large.search" && aws_opensearch_domain.this.cluster_config[0].instance_count == 6 && aws_opensearch_domain.this.cluster_config[0].dedicated_master_enabled && aws_opensearch_domain.this.cluster_config[0].dedicated_master_type == "m7g.large.search" && aws_opensearch_domain.this.cluster_config[0].dedicated_master_count == 5 && aws_opensearch_domain.this.cluster_config[0].multi_az_with_standby_enabled
    error_message = "The servers must reach AWS."
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].warm_enabled && aws_opensearch_domain.this.cluster_config[0].warm_type == "ultrawarm1.medium.search" && aws_opensearch_domain.this.cluster_config[0].warm_count == 3 && aws_opensearch_domain.this.cluster_config[0].cold_storage_options[0].enabled && aws_opensearch_domain.this.cluster_config[0].node_options[0].node_type == "coordinator" && aws_opensearch_domain.this.cluster_config[0].node_options[0].node_config[0].count == 4 && aws_opensearch_domain.this.cluster_config[0].node_options[0].node_config[0].type == "c7g.large.search"
    error_message = "Warm, cold and coordinator nodes must reach AWS."
  }

  assert {
    condition     = aws_opensearch_domain.this.ebs_options[0].volume_size == 100 && aws_opensearch_domain.this.ebs_options[0].iops == 4000 && aws_opensearch_domain.this.ebs_options[0].throughput == 250 && aws_opensearch_domain.this.tags["Team"] == "x" && aws_opensearch_domain.this.tags["Name"] == "shop-dev-main" && aws_opensearch_domain.this.advanced_options["indices.fielddata.cache.size"] == "20"
    error_message = "Disks, tags and options must reach AWS."
  }

  assert {
    condition     = aws_opensearch_domain.this.domain_endpoint_options[0].custom_endpoint == "search.example.com" && aws_opensearch_domain.this.domain_endpoint_options[0].custom_endpoint_enabled && aws_opensearch_domain.this.domain_endpoint_options[0].tls_security_policy == "Policy-Min-TLS-1-2-RFC9151-FIPS-2024-08" && aws_opensearch_domain.this.ip_address_type == "dualstack" && output.endpoint == "vpc-main.aos.eu-west-1.on.aws" && output.dashboard_url == "https://search.example.com/_dashboards"
    error_message = "The own name and IPv6 must be used."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(local.access_policy).Statement : statement.Sid]) == jsonencode(["Admin", "AdminOtherDomains", "WriteApp", "OtherDomainsApp", "ReadPartnerJob", "SearchPartnerJob", "OtherDomainsPartnerJob", "LoginInsideOpenSearch", "LoginInsideOpenSearchOtherDomains"]) && jsonencode(jsondecode(local.access_policy).Statement[4].Action) == jsonencode(["es:ESHttpGet", "es:ESHttpHead"]) && jsonencode(jsondecode(local.access_policy).Statement[4].Principal.AWS) == jsonencode(["arn:aws:iam::444455556666:role/job"]) && jsondecode(local.access_policy).Statement[5].Action[0] == "es:ESHttpPost" && contains(jsondecode(local.access_policy).Statement[5].Resource, "arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main/*/_search") && !contains(jsondecode(local.access_policy).Statement[5].Resource, "arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main/*") && jsonencode(jsondecode(local.access_policy).Statement[7].Principal.AWS) == jsonencode(["*"])
    error_message = "Each client has its rights, and SAML and JWT reach the login."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(local.access_policy).Statement : [statement.Principal.AWS[0], statement.Resource] if contains(statement.Action, "es:ESCrossClusterGet")]) == jsonencode([for principal in ["arn:aws:iam::111122223333:role/admin", "arn:aws:iam::111122223333:role/app", "arn:aws:iam::444455556666:role/job", "*"] : [principal, ["arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main"]]])
    error_message = "Everybody who gets in may also ask through another domain. AWS wants this right on the domain itself, without /*."
  }

  assert {
    condition     = aws_opensearch_domain_saml_options.this[0].saml_options[0].master_backend_role == "admins" && aws_opensearch_domain_saml_options.this[0].saml_options[0].roles_key == "groups" && aws_opensearch_domain_saml_options.this[0].saml_options[0].subject_key == "mail" && aws_opensearch_domain_saml_options.this[0].saml_options[0].session_timeout_minutes == 5 && aws_opensearch_domain_saml_options.this[0].saml_options[0].idp[0].entity_id == "https://login.example.com" && aws_opensearch_domain_saml_options.this[0].saml_options[0].idp[0].metadata_content == "<EntityDescriptor/>"
    error_message = "SAML must reach AWS."
  }

  assert {
    condition     = aws_opensearch_domain.this.advanced_security_options[0].jwt_options[0].enabled && aws_opensearch_domain.this.advanced_security_options[0].jwt_options[0].jwks_url == "https://login.example.com/jwks.json" && aws_opensearch_domain.this.advanced_security_options[0].jwt_options[0].subject_key == "name" && aws_opensearch_domain.this.advanced_security_options[0].jwt_options[0].roles_key == "groups" && aws_opensearch_domain.this.identity_center_options[0].enabled_api_access && aws_opensearch_domain.this.identity_center_options[0].subject_key == "Email" && aws_opensearch_domain.this.identity_center_options[0].roles_key == "GroupId" && aws_opensearch_domain.this.identity_center_options[0].identity_center_instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    error_message = "JWT and Identity Center must reach AWS."
  }

  assert {
    condition     = aws_opensearch_domain.this.aiml_options[0].natural_language_query_generation_options[0].desired_state == "DISABLED" && aws_opensearch_domain.this.aiml_options[0].s3_vectors_engine[0].enabled && !aws_opensearch_domain.this.aiml_options[0].serverless_vector_acceleration[0].enabled
    error_message = "Each feature for AI is sent."
  }

  assert {
    condition     = aws_opensearch_domain.this.off_peak_window_options[0].off_peak_window[0].window_start_time[0].hours == 23 && aws_opensearch_domain.this.off_peak_window_options[0].off_peak_window[0].window_start_time[0].minutes == 59 && !aws_opensearch_domain.this.software_update_options[0].auto_software_update_enabled && aws_opensearch_domain.this.deployment_strategy_options[0].deployment_strategy == "CapacityOptimized"
    error_message = "The maintenance must reach AWS."
  }

  assert {
    condition     = aws_opensearch_package.this["words"].package_name == "shop-dev-main-words" && aws_opensearch_package.this["words"].package_type == "TXT-DICTIONARY" && aws_opensearch_package.this["words"].engine_version == null && aws_opensearch_package.this["words"].package_source[0].s3_key == "words.txt" && aws_opensearch_package.this["tool"].package_type == "ZIP-PLUGIN" && aws_opensearch_package.this["tool"].engine_version == "OpenSearch_3.9" && aws_opensearch_package_association.this["words"].package_id == "F111111111" && output.package_paths["words"] == "analyzers/F111111111"
    error_message = "Dictionary and plugin must be joined with the domain."
  }

  assert {
    condition     = jsonencode(aws_opensearch_vpc_endpoint.this["office"].vpc_options[0].subnet_ids) == jsonencode(["subnet-0123456789abcdef9"]) && jsonencode(aws_opensearch_vpc_endpoint.this["office"].vpc_options[0].security_group_ids) == jsonencode(["sg-0123456789abcdef9"]) && aws_opensearch_authorize_vpc_endpoint_access.this["444455556666"].account == "444455556666" && output.vpc_endpoint_addresses["office"] == "vpce-main.eu-west-1.es.amazonaws.com"
    error_message = "Other VPCs and accounts get their entrance."
  }

  assert {
    condition     = aws_opensearch_outbound_connection.this["near"].accept_connection && !aws_opensearch_outbound_connection.this["far"].accept_connection && !aws_opensearch_outbound_connection.this["neighbour"].accept_connection && aws_opensearch_outbound_connection.this["far"].remote_domain_info[0].region == "eu-central-1" && aws_opensearch_outbound_connection.this["far"].remote_domain_info[0].owner_id == "444455556666" && aws_opensearch_outbound_connection.this["far"].remote_domain_info[0].domain_name == "far" && aws_opensearch_outbound_connection.this["far"].connection_properties[0].cross_cluster_search[0].skip_unavailable == "ENABLED" && aws_opensearch_outbound_connection.this["near"].connection_properties[0].cross_cluster_search[0].skip_unavailable == "DISABLED" && aws_opensearch_inbound_connection_accepter.this["reports"].connection_id == "a1b2c3d4-5678" && length(output.connection_ids) == 3
    error_message = "Only near domains are accepted here."
  }

  assert {
    condition     = jsonencode(sort([for log in aws_opensearch_domain.this.log_publishing_options : log.log_type])) == jsonencode(["AUDIT_LOGS", "ES_APPLICATION_LOGS", "INDEX_SLOW_LOGS", "SEARCH_SLOW_LOGS"]) && jsonencode(keys(output.log_group_arns)) == jsonencode(["audit", "errors", "slow_searches", "slow_writes"])
    error_message = "Each log has its own group."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["cluster_red", "cluster_yellow", "coordinator_cpu", "disk_space", "key_disabled", "key_lost", "master_cpu", "master_memory", "memory", "node_missing", "search_queue", "server_errors", "snapshot_failed", "warm_cpu", "write_queue", "writes_blocked"]) && local.alarms["memory"].threshold == 90 && local.alarms["disk_space"].threshold == 25600 && local.alarms["disk_space"].comparison_operator == "LessThanOrEqualToThreshold" && local.alarms["node_missing"].threshold == 13 && local.alarms["cluster_red"].comparison_operator == "GreaterThanOrEqualToThreshold" && jsonencode(local.alarms["cluster_red"].dimensions) == jsonencode({ ClientId = "111122223333", DomainName = "shop-dev-main" }) && local.alarms["server_errors"].metric_queries.percent.return_data
    error_message = "Alarms must fit the servers."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern)) == jsonencode({ "detail-type" = ["Amazon OpenSearch Service Cluster Status Notification"], resources = ["arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main"], source = ["aws.es"] }) && length(jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern)["detail-type"]) == 5 && aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["one"].state == "ENABLED" && aws_cloudwatch_event_target.alert["one"].arn == "arn:aws:sns:eu-west-1:111122223333:team" && length(output.alert_rule_arns) == 2
    error_message = "Alerts name only this domain."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_opensearch_domain.this.domain_name == "shop-dev-main" && aws_opensearch_domain.this.engine_version == "OpenSearch_3.9" && aws_opensearch_domain.this.ip_address_type == "ipv4"
    error_message = "The newest version, with the name of the inputs."
  }

  assert {
    condition     = jsonencode(aws_opensearch_domain.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].instance_type == "m7g.medium.search" && aws_opensearch_domain.this.cluster_config[0].instance_count == 1 && !aws_opensearch_domain.this.cluster_config[0].zone_awareness_enabled && !aws_opensearch_domain.this.cluster_config[0].dedicated_master_enabled && !aws_opensearch_domain.this.cluster_config[0].warm_enabled && !aws_opensearch_domain.this.cluster_config[0].multi_az_with_standby_enabled && length(aws_opensearch_domain.this.cluster_config[0].node_options) == 0
    error_message = "One small server in one zone."
  }

  assert {
    condition     = aws_opensearch_domain.this.ebs_options[0].ebs_enabled && aws_opensearch_domain.this.ebs_options[0].volume_type == "gp3" && aws_opensearch_domain.this.ebs_options[0].volume_size == 10 && aws_opensearch_domain.this.ebs_options[0].iops == 3000 && aws_opensearch_domain.this.ebs_options[0].throughput == 125
    error_message = "The smallest gp3 disk, with the free speed."
  }

  assert {
    condition     = aws_opensearch_domain.this.encrypt_at_rest[0].enabled && aws_opensearch_domain.this.encrypt_at_rest[0].kms_key_id == var.kms_key_arn && aws_opensearch_domain.this.node_to_node_encryption[0].enabled && aws_opensearch_domain.this.domain_endpoint_options[0].enforce_https && aws_opensearch_domain.this.domain_endpoint_options[0].tls_security_policy == "Policy-Min-TLS-1-2-PFS-2023-10" && !aws_opensearch_domain.this.domain_endpoint_options[0].custom_endpoint_enabled
    error_message = "Everything is encrypted."
  }

  assert {
    condition     = aws_opensearch_domain.this.advanced_security_options[0].enabled && !aws_opensearch_domain.this.advanced_security_options[0].internal_user_database_enabled && aws_opensearch_domain.this.advanced_security_options[0].master_user_options[0].master_user_arn == "arn:aws:iam::111122223333:role/admin" && length(aws_opensearch_domain.this.advanced_security_options[0].jwt_options) == 0
    error_message = "Only the admin role has rights inside, and there is no password."
  }

  assert {
    condition     = length(aws_opensearch_domain.this.vpc_options[0].subnet_ids) == 1 && jsonencode(aws_opensearch_domain.this.vpc_options[0].security_group_ids) == jsonencode(["sg-0123456789abcdef0"])
    error_message = "The domain is private."
  }

  assert {
    condition     = jsonencode(jsondecode(local.access_policy).Statement) == jsonencode([{ Action = ["es:ESHttpDelete", "es:ESHttpGet", "es:ESHttpHead", "es:ESHttpPatch", "es:ESHttpPost", "es:ESHttpPut"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:role/admin"] }, Resource = ["arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main/*"], Sid = "Admin" }, { Action = ["es:ESCrossClusterGet"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:role/admin"] }, Resource = ["arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main"], Sid = "AdminOtherDomains" }])
    error_message = "Only the admin role gets in."
  }

  assert {
    condition     = aws_opensearch_domain.this.auto_tune_options[0].desired_state == "ENABLED" && aws_opensearch_domain.this.auto_tune_options[0].use_off_peak_window && aws_opensearch_domain.this.off_peak_window_options[0].off_peak_window[0].window_start_time[0].hours == 0 && aws_opensearch_domain.this.software_update_options[0].auto_software_update_enabled && aws_opensearch_domain.this.deployment_strategy_options[0].deployment_strategy == "Default"
    error_message = "AWS cares for the domain in the quiet hours."
  }

  assert {
    condition     = length(aws_opensearch_domain.this.log_publishing_options) + length(aws_opensearch_domain.this.cognito_options) + length(aws_opensearch_domain.this.identity_center_options) + length(aws_opensearch_domain_saml_options.this) + length(module.cognito_role) + length(aws_opensearch_package.this) + length(aws_opensearch_vpc_endpoint.this) + length(aws_opensearch_authorize_vpc_endpoint_access.this) + length(aws_opensearch_outbound_connection.this) + length(aws_opensearch_inbound_connection_accepter.this) + length(output.alarm_arns) + length(output.alert_rule_arns) + length(output.log_group_arns) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.id == "111122223333/shop-dev-main" && output.arn == "arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main" && output.name == "shop-dev-main" && output.endpoint == "vpc-main.eu-west-1.es.amazonaws.com" && output.dashboard_url == "https://vpc-main.eu-west-1.es.amazonaws.com/_dashboards"
    error_message = "The outputs must be there."
  }

  assert {
    condition     = output.id == run.defaults.id
    error_message = "The domain must stay."
  }
}

run "policies_for_roles" {
  command   = apply
  state_key = "all"

  assert {
    condition     = jsonencode(jsondecode(output.reader_policy_json).Statement[0]) == jsonencode({ Action = ["es:ESHttpGet", "es:ESHttpHead"], Effect = "Allow", Resource = ["arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main/*"], Sid = "Read" }) && jsondecode(output.reader_policy_json).Statement[1].Resource[0] == "arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main/_search" && length(jsondecode(output.reader_policy_json).Statement) == 3 && length(jsondecode(output.writer_policy_json).Statement[0].Action) == 6 && jsonencode(jsondecode(output.reader_policy_json).Statement[2]) == jsonencode({ Action = ["es:ESCrossClusterGet"], Effect = "Allow", Resource = ["arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main"], Sid = "OtherDomains" }) && jsonencode(jsondecode(output.writer_policy_json).Statement[1]) == jsonencode(jsondecode(output.reader_policy_json).Statement[2])
    error_message = "A reader only reads and searches."
  }
}

run "public_with_own_disks" {
  command   = apply
  state_key = "public"

  variables {
    subnets            = {}
    security_group_ids = []
    public_access      = { zones = 2 }
    encryption         = "aws_key"
    kms_key_arn        = null
    data_nodes         = { type = "i8g.large.search" }
    cognito            = { user_pool_id = "eu-west-1_AbCdEf123", identity_pool_id = "eu-west-1:0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b" }
    alarms             = { create = true }
    jwt                = { public_key = "-----BEGIN PUBLIC KEY-----" }
  }

  assert {
    condition     = length(aws_opensearch_domain.this.vpc_options) == 0 && aws_opensearch_domain.this.cluster_config[0].instance_count == 2 && aws_opensearch_domain.this.cluster_config[0].zone_awareness_config[0].availability_zone_count == 2 && !aws_opensearch_domain.this.ebs_options[0].ebs_enabled && aws_opensearch_domain.this.ebs_options[0].volume_size == null && length(data.aws_kms_key.this) == 0
    error_message = "A public domain in two zones with its own disks."
  }

  assert {
    condition     = aws_opensearch_domain.this.cognito_options[0].enabled && aws_opensearch_domain.this.cognito_options[0].user_pool_id == "eu-west-1_AbCdEf123" && aws_opensearch_domain.this.cognito_options[0].role_arn == "arn:aws:iam::111122223333:role/mocked" && length(module.cognito_role) == 1 && aws_opensearch_domain.this.advanced_security_options[0].jwt_options[0].public_key == "-----BEGIN PUBLIC KEY-----"
    error_message = "Cognito must get its role."
  }

  assert {
    condition     = local.alarms["disk_space"].threshold == 20480 && !contains(keys(local.alarms), "key_lost") && !contains(keys(local.alarms), "master_cpu") && local.alarms["node_missing"].threshold == 1
    error_message = "Alarms must fit."
  }
}

run "one_zone_t3" {
  command   = apply
  state_key = "t3"

  variables {
    subnets    = { eu-west-1a = "subnet-0123456789abcdef0" }
    data_nodes = { type = "t3.small.search", disk_gib = 10 }
    cognito    = { user_pool_id = "eu-west-1_AbCdEf123", identity_pool_id = "eu-west-1:0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = !aws_opensearch_domain.this.cluster_config[0].zone_awareness_enabled && length(aws_opensearch_domain.this.cluster_config[0].zone_awareness_config) == 0 && aws_opensearch_domain.this.cluster_config[0].instance_count == 1 && aws_opensearch_domain.this.auto_tune_options[0].desired_state == "DISABLED" && !aws_opensearch_domain.this.auto_tune_options[0].use_off_peak_window && aws_opensearch_domain.this.cognito_options[0].role_arn == "arn:aws:iam::111122223333:role/own" && length(module.cognito_role) == 0
    error_message = "T3 has no Auto-Tune, and an own role is used."
  }
}

run "warm_that_writes" {
  command = plan

  variables {
    data_nodes   = { type = "oi2.large.search" }
    master_nodes = {}
    warm_nodes   = { type = "oi2.8xlarge.search", count = 3 }
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].warm_type == "oi2.8xlarge.search" && !aws_opensearch_domain.this.cluster_config[0].cold_storage_options[0].enabled && aws_opensearch_domain.this.cluster_config[0].dedicated_master_count == 3
    error_message = "oi2 can be warm."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    data_nodes  = { type = null, count = null, disk_gib = null, iops = null, mib_per_second = null }
    maintenance = { start_hour = null, start_minute = null, software_updates = null, auto_tune = null, save_capacity = null }
    logs        = { create = null, types = null, retention_in_days = null }
    alarms      = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    clients     = { app = { principal_arns = ["arn:aws:iam::111122223333:role/app"], access = null } }
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].instance_count == 1 && aws_opensearch_domain.this.auto_tune_options[0].desired_state == "ENABLED" && jsondecode(local.access_policy).Statement[2].Sid == "ReadApp" && length(output.alarm_arns) + length(output.log_group_arns) == 0
    error_message = "Null must be the same as not set."
  }
}

run "china" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    kms_key_arn    = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    admin_role_arn = "arn:aws-cn:iam::111122223333:role/admin"
  }

  assert {
    condition     = jsondecode(local.access_policy).Statement[0].Resource[0] == "arn:aws-cn:es:cn-north-1:111122223333:domain/shop-dev-main/*"
    error_message = "ARNs must have the right partition."
  }
}

run "new_name_fails" {
  command   = plan
  state_key = "all"

  variables {
    name = "other"
  }

  expect_failures = [terraform_data.fixed]
}

run "new_key_fails" {
  command   = plan
  state_key = "all"

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
  }

  expect_failures = [terraform_data.fixed]
}

run "aws_key_later_fails" {
  command   = plan
  state_key = "all"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [terraform_data.fixed]
}

run "public_later_fails" {
  command   = plan
  state_key = "all"

  variables {
    subnets            = {}
    security_group_ids = []
    public_access      = {}
  }

  expect_failures = [terraform_data.fixed]
}

run "own_name_keeps_domain" {
  command   = apply
  state_key = "all"

  variables {
    name        = "other"
    domain_name = "shop-dev-main"
  }

  assert {
    condition     = aws_opensearch_domain.this.domain_name == "shop-dev-main" && aws_opensearch_domain.this.tags["Name"] == "shop-dev-other"
    error_message = "domain_name keeps the domain."
  }
}

run "policy_too_long_fails" {
  command = plan

  variables {
    clients = { for index in range(400) : "c${index}" => { principal_arns = ["arn:aws:iam::111122223333:role/${join("", [for step in range(60) : "a"])}"] } }
  }

  expect_failures = [aws_opensearch_domain.this]
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "PendingDeletion", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "signing_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "SIGN_VERIFY", key_spec = "RSA_2048", key_manager = "CUSTOMER" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name        = "a b"
    domain_name = "x-main"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name        = join("", [for index in range(200) : "a"])
    domain_name = "x-main"
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "domain_name_long_fails" {
  command = plan

  variables {
    name = "a-name-that-is-much-too-long"
  }

  expect_failures = [var.domain_name]
}

run "domain_name_capital_fails" {
  command = plan

  variables {
    domain_name = "Main"
  }

  expect_failures = [var.domain_name]
}

run "engine_old_fails" {
  command = plan

  variables {
    engine_version = "2.19"
  }

  expect_failures = [var.engine_version]
}

run "engine_zero_fails" {
  command = plan

  variables {
    engine_version = "3.0"
  }

  expect_failures = [var.engine_version]
}

run "engine_gap_fails" {
  command = plan

  variables {
    engine_version = "3.8"
  }

  expect_failures = [var.engine_version]
}

run "data_type_size_fails" {
  command = plan

  variables {
    data_nodes = { type = "m7i.medium.search" }
  }

  expect_failures = [var.data_nodes]
}

run "data_many_alone_fails" {
  command = plan

  variables {
    data_nodes = { count = 11 }
  }

  expect_failures = [var.master_nodes]
}

run "data_many_medium" {
  command = plan

  variables {
    engine_version = "3.3"
    data_nodes     = { type = "r8gd.medium.search", count = 11 }
    master_nodes   = {}
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].instance_type == "r8gd.medium.search" && aws_opensearch_domain.this.cluster_config[0].instance_count == 11 && aws_opensearch_domain.this.engine_version == "OpenSearch_3.3"
    error_message = "With master nodes there can be more than ten data nodes."
  }
}

run "data_type_old_fails" {
  command = plan

  variables {
    data_nodes = { type = "m5.large.search" }
  }

  expect_failures = [var.data_nodes]
}

run "data_count_zones_fails" {
  command = plan

  variables {
    subnets            = {}
    security_group_ids = []
    public_access      = { zones = 3 }
    data_nodes         = { count = 2 }
  }

  expect_failures = [var.data_nodes]
}

run "data_t3_count_fails" {
  command = plan

  variables {
    data_nodes   = { type = "t3.small.search", count = 11 }
    master_nodes = {}
  }

  expect_failures = [var.data_nodes]
}

run "data_own_disk_fails" {
  command = plan

  variables {
    data_nodes = { type = "i8g.large.search", disk_gib = 10 }
  }

  expect_failures = [var.data_nodes]
}

run "or_nodes_start_with_their_smallest_disk" {
  command = plan

  variables {
    data_nodes = { type = "or2.medium.search" }
  }

  assert {
    condition     = aws_opensearch_domain.this.ebs_options[0].volume_size == 20
    error_message = "AWS takes at least 20 GiB for or2."
  }
}

run "coordinators_start_small" {
  command = plan

  variables {
    master_nodes      = {}
    coordinator_nodes = {}
  }

  assert {
    condition     = one([for option in aws_opensearch_domain.this.cluster_config[0].node_options : option.node_config[0].type]) == "m7g.medium.search"
    error_message = "Coordinator nodes start with the size of the data nodes."
  }
}

run "data_disk_small_fails" {
  command = plan

  variables {
    data_nodes = { type = "or2.large.search", disk_gib = 19 }
  }

  expect_failures = [var.data_nodes]
}

run "data_disk_big_fails" {
  command = plan

  variables {
    data_nodes = { disk_gib = 36865 }
  }

  expect_failures = [var.data_nodes]
}

run "data_iops_fails" {
  command = plan

  variables {
    data_nodes = { iops = 2999 }
  }

  expect_failures = [var.data_nodes]
}

run "data_speed_fails" {
  command = plan

  variables {
    data_nodes = { mib_per_second = 2001 }
  }

  expect_failures = [var.data_nodes]
}

run "master_two_fails" {
  command = plan

  variables {
    master_nodes = { count = 2 }
  }

  expect_failures = [var.master_nodes]
}

run "master_intel_fails" {
  command = plan

  variables {
    data_nodes   = { type = "or2.large.search" }
    master_nodes = { type = "m7i.large.search" }
  }

  expect_failures = [var.master_nodes]
}

run "coordinator_alone_fails" {
  command = plan

  variables {
    coordinator_nodes = {}
  }

  expect_failures = [var.coordinator_nodes]
}

run "coordinator_one_fails" {
  command = plan

  variables {
    master_nodes      = {}
    coordinator_nodes = { count = 1 }
  }

  expect_failures = [var.coordinator_nodes]
}

run "warm_alone_fails" {
  command = plan

  variables {
    warm_nodes = {}
  }

  expect_failures = [var.warm_nodes]
}

run "warm_type_fails" {
  command = plan

  variables {
    master_nodes = {}
    warm_nodes   = { type = "m7g.large.search" }
  }

  expect_failures = [var.warm_nodes]
}

run "warm_one_fails" {
  command = plan

  variables {
    master_nodes = {}
    warm_nodes   = { count = 1 }
  }

  expect_failures = [var.warm_nodes]
}

run "warm_many_fails" {
  command = plan

  variables {
    master_nodes = {}
    warm_nodes   = { count = 151 }
  }

  expect_failures = [var.warm_nodes]
}

run "warm_oi2_data_fails" {
  command = plan

  variables {
    master_nodes = {}
    warm_nodes   = { type = "oi2.large.search" }
  }

  expect_failures = [var.warm_nodes]
}

run "warm_oi2_cold_fails" {
  command = plan

  variables {
    data_nodes   = { type = "or2.large.search" }
    master_nodes = {}
    warm_nodes   = { type = "oi2.large.search", cold = true }
  }

  expect_failures = [var.warm_nodes]
}

run "three_data_nodes_take_three_zones" {
  command = plan

  variables {
    data_nodes = { count = 3 }
    alarms     = { create = true }
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].instance_count == 3 && aws_opensearch_domain.this.cluster_config[0].zone_awareness_config[0].availability_zone_count == 3 && length(aws_opensearch_domain.this.vpc_options[0].subnet_ids) == 3 && contains(keys(local.alarms), "cluster_yellow")
    error_message = "data_nodes.count = 3 must take all three zones."
  }
}

run "two_data_nodes_take_two_zones" {
  command = plan

  variables {
    data_nodes = { count = 2 }
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].zone_awareness_config[0].availability_zone_count == 2 && jsonencode(sort(aws_opensearch_domain.this.vpc_options[0].subnet_ids)) == jsonencode(["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"])
    error_message = "Two servers must take the first two zones."
  }
}

run "one_data_node_has_no_yellow_alarm" {
  command = plan

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = contains(keys(local.alarms), "cluster_red") && !contains(keys(local.alarms), "cluster_yellow")
    error_message = "A domain with one server cannot place copies, so the yellow alarm would never stop."
  }
}

run "public_is_one_zone" {
  command = plan

  variables {
    subnets            = {}
    security_group_ids = []
    public_access      = {}
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].instance_count == 1 && !aws_opensearch_domain.this.cluster_config[0].zone_awareness_enabled
    error_message = "A public domain starts with one server in one zone."
  }
}

run "standby_one_node_fails" {
  command = plan

  variables {
    master_nodes = {}
    standby      = true
  }

  expect_failures = [var.standby]
}

run "standby_masters_fails" {
  command = plan

  variables {
    standby    = true
    data_nodes = { count = 3 }
  }

  expect_failures = [var.standby]
}

run "standby_count_fails" {
  command = plan

  variables {
    master_nodes = {}
    standby      = true
    data_nodes   = { count = 4 }
  }

  expect_failures = [var.standby]
}

run "standby_type_fails" {
  command = plan

  variables {
    master_nodes = {}
    standby      = true
    data_nodes   = { type = "m8g.large.search", count = 3 }
  }

  expect_failures = [var.standby]
}

run "subnets_wrong_fails" {
  command = plan

  variables {
    subnets = { a = "x" }
  }

  expect_failures = [var.subnets]
}

run "subnets_missing_fails" {
  command = plan

  variables {
    subnets            = {}
    security_group_ids = []
  }

  expect_failures = [var.subnets]
}

run "subnets_and_public_fails" {
  command = plan

  variables {
    public_access = {}
  }

  expect_failures = [var.subnets]
}

run "security_group_wrong_fails" {
  command = plan

  variables {
    security_group_ids = ["x"]
  }

  expect_failures = [var.security_group_ids]
}

run "security_group_missing_fails" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "public_zones_fails" {
  command = plan

  variables {
    subnets            = {}
    security_group_ids = []
    public_access      = { zones = 4 }
  }

  expect_failures = [var.public_access]
}

run "ip_type_fails" {
  command = plan

  variables {
    ip_type = "ipv6"
  }

  expect_failures = [var.ip_type]
}

run "tls_policy_fails" {
  command = plan

  variables {
    tls_policy = "Policy-Min-TLS-1-0-2019-07"
  }

  expect_failures = [var.tls_policy]
}

run "custom_domain_fails" {
  command = plan

  variables {
    custom_domain = { name = "search", certificate_arn = "x" }
  }

  expect_failures = [var.custom_domain]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "admin_role_arn_fails" {
  command = plan

  variables {
    admin_role_arn = "admin"
  }

  expect_failures = [var.admin_role_arn]
}

run "clients_arn_fails" {
  command = plan

  variables {
    clients = { a = { principal_arns = ["*"] } }
  }

  expect_failures = [var.clients]
}

run "clients_access_fails" {
  command = plan

  variables {
    clients = { a = { principal_arns = ["arn:aws:iam::111122223333:role/a"], access = "admin" } }
  }

  expect_failures = [var.clients]
}

run "saml_xml_fails" {
  command = plan

  variables {
    saml = { entity_id = "https://x.example.com", metadata_xml = "x" }
  }

  expect_failures = [var.saml]
}

run "saml_entity_id_fails" {
  command = plan

  variables {
    saml = { entity_id = "JumpCloud", metadata_xml = "EntityDescriptor" }
  }

  expect_failures = [var.saml]
}

run "saml_with_dualstack" {
  command   = apply
  state_key = "saml"

  variables {
    ip_type = "dualstack"
    saml    = { entity_id = "urn:example:login", metadata_xml = "EntityDescriptor" }
  }

  assert {
    condition     = output.dashboard_url == "https://vpc-main.eu-west-1.es.amazonaws.com/_dashboards" && output.endpoint == "vpc-main.aos.eu-west-1.on.aws"
    error_message = "People with SAML cannot log in at the dualstack address."
  }
}

run "dashboard_with_dualstack" {
  command   = apply
  state_key = "dualstack"

  variables {
    ip_type = "dualstack"
  }

  assert {
    condition     = output.dashboard_url == "https://vpc-main.aos.eu-west-1.on.aws/_dashboards"
    error_message = "Without SAML the dualstack address is right."
  }
}

run "saml_and_cognito_fails" {
  command = plan

  variables {
    saml    = { entity_id = "https://x.example.com", metadata_xml = "EntityDescriptor" }
    cognito = { user_pool_id = "eu-west-1_A", identity_pool_id = "eu-west-1:0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  }

  expect_failures = [var.saml]
}

run "cognito_pool_fails" {
  command = plan

  variables {
    cognito = { user_pool_id = "x", identity_pool_id = "y" }
  }

  expect_failures = [var.cognito]
}

run "cognito_role_fails" {
  command = plan

  variables {
    cognito = { user_pool_id = "eu-west-1_A", identity_pool_id = "eu-west-1:0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", role = { arn = "x" } }
  }

  expect_failures = [var.cognito]
}

run "jwt_none_fails" {
  command = plan

  variables {
    jwt = {}
  }

  expect_failures = [var.jwt]
}

run "jwt_http_fails" {
  command = plan

  variables {
    jwt = { jwks_url = "http://x" }
  }

  expect_failures = [var.jwt]
}

run "jwt_version_fails" {
  command = plan

  variables {
    engine_version = "3.1"
    jwt            = { jwks_url = "https://x.example.com" }
  }

  expect_failures = [var.jwt]
}

run "identity_center_fails" {
  command = plan

  variables {
    identity_center = { instance_arn = "x" }
  }

  expect_failures = [var.identity_center]
}

run "ai_vectors_type_fails" {
  command = plan

  variables {
    ai = { s3_vectors = true }
  }

  expect_failures = [var.ai]
}

run "maintenance_hour_fails" {
  command = plan

  variables {
    maintenance = { start_hour = 24 }
  }

  expect_failures = [var.maintenance]
}

run "maintenance_standby_fails" {
  command = plan

  variables {
    data_nodes   = { count = 3 }
    master_nodes = {}
    standby      = true
    maintenance  = { auto_tune = false }
  }

  expect_failures = [var.maintenance]
}

run "advanced_options_fails" {
  command = plan

  variables {
    advanced_options = { x = "y" }
  }

  expect_failures = [var.advanced_options]
}

run "packages_type_fails" {
  command = plan

  variables {
    packages = { a = { bucket = "files", key = "a.txt", type = "x" } }
  }

  expect_failures = [var.packages]
}

run "packages_name_fails" {
  command = plan

  variables {
    packages = { this-label-is-too-long-here = { bucket = "files", key = "a.txt" } }
  }

  expect_failures = [var.packages]
}

run "packages_key_fails" {
  command = plan

  variables {
    packages = { a = { bucket = "files", key = "a.zip" } }
  }

  expect_failures = [var.packages]
}

run "vpc_endpoints_empty_fails" {
  command = plan

  variables {
    vpc_endpoints = { a = { subnet_ids = [], security_group_ids = [] } }
  }

  expect_failures = [var.vpc_endpoints]
}

run "vpc_endpoints_public_fails" {
  command = plan

  variables {
    subnets            = {}
    security_group_ids = []
    public_access      = {}
    vpc_endpoints      = { a = { subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.vpc_endpoints]
}

run "vpc_endpoint_accounts_fails" {
  command = plan

  variables {
    vpc_endpoint_accounts = ["1"]
  }

  expect_failures = [var.vpc_endpoint_accounts]
}

run "connections_fails" {
  command = plan

  variables {
    connections = { a = { domain_arn = "x" } }
  }

  expect_failures = [var.connections]
}

run "connections_t3_fails" {
  command = plan

  variables {
    data_nodes  = { type = "t3.medium.search" }
    connections = { near = { domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/near" } }
  }

  expect_failures = [var.connections]
}

run "accept_connections_fails" {
  command = plan

  variables {
    accept_connections = { a = "x" }
  }

  expect_failures = [var.accept_connections]
}

run "logs_type_fails" {
  command = plan

  variables {
    logs = { types = ["x"] }
  }

  expect_failures = [var.logs]
}

run "logs_days_fails" {
  command = plan

  variables {
    logs = { retention_in_days = 2 }
  }

  expect_failures = [var.logs]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["master_cpu"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alerts_label_fails" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:x", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "coordinator_nodes_off_again" {
  command = plan

  variables {
    data_nodes        = { count = 3 }
    master_nodes      = {}
    coordinator_nodes = { enabled = false }
    alarms            = { create = true }
  }

  assert {
    condition     = !aws_opensearch_domain.this.cluster_config[0].node_options[0].node_config[0].enabled
    error_message = "AWS takes these servers away only when it is told so."
  }

  assert {
    condition     = local.alarms["node_missing"].threshold == 5 && !contains(keys(local.alarms), "coordinator_cpu")
    error_message = "Servers that are switched off must not count, or the alarm rings for ever."
  }
}
