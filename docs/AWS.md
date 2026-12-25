# AWS Infrastructure Architecture & Standards Guide

This document defines the architecture, compliance baselines, cryptographic standards, module catalog, and consumption patterns for Amazon Web Services (AWS) infrastructure modules within this repository.

Every AWS module is located under [`modules/aws/`](../modules/aws/) and engineered in strict alignment with the **AWS Well-Architected Framework**, **CIS AWS Foundations Benchmarks (v3.0)**, and organizational security policies.

---

## 1. AWS Module Catalog

All AWS modules are organized into functional domain categories under `modules/aws/`:

| Domain | Module Directory | Primary AWS Resources Managed | Compliance Baseline |
| --- | --- | --- | :---: |
| **Account settings** | [`modules/aws/account-settings/iam`](../modules/aws/account-settings/iam) | `aws_iam_account_alias`, `aws_iam_account_password_policy`, `aws_iam_outbound_web_identity_federation` | CIS IAM Password Policy |
| | [`modules/aws/account-settings/s3`](../modules/aws/account-settings/s3) | `aws_s3_account_public_access_block`, `aws_s3control_storage_lens_configuration`, `aws_glue_catalog` | Account Baseline |
| | [`modules/aws/account-settings/ec2`](../modules/aws/account-settings/ec2) | `aws_vpc_block_public_access_options`, `aws_ebs_encryption_by_default`, `aws_ec2_instance_metadata_defaults`, `aws_ec2_image_block_public_access` | Account Baseline |
| | [`modules/aws/account-settings/cloudwatch`](../modules/aws/account-settings/cloudwatch) | `aws_cloudwatch_log_account_policy`, `aws_observabilityadmin_telemetry_enrichment`, `aws_observabilityadmin_s3_table_integration` | Account-wide Telemetry |
| | [`modules/aws/account-settings/resilience`](../modules/aws/account-settings/resilience) | `aws_arczonalshift_autoshift_observer_notification_status`, `aws_fis_safety_lever_state` | Zone Problems, Stop for Failure Tests |
| | [`modules/aws/account-settings/ssm`](../modules/aws/account-settings/ssm) | `aws_ssm_service_setting`, `aws_ssm_document` | Account Baseline |
| | [`modules/aws/account-settings/ses`](../modules/aws/account-settings/ses) | `aws_sesv2_account_suppression_attributes`, `aws_sesv2_account_vdm_attributes` | Sender Reputation |
| | [`modules/aws/account-settings/sns`](../modules/aws/account-settings/sns) | `aws_sns_sms_preferences` | SMS Spending Limit |
| | [`modules/aws/account-settings/backup`](../modules/aws/account-settings/backup) | `aws_backup_region_settings`, `aws_backup_global_settings` | Backups for Every Service |
| | [`modules/aws/account-settings/ecr`](../modules/aws/account-settings/ecr) | `aws_ecr_registry_scanning_configuration`, `aws_ecr_replication_configuration`, `aws_ecr_registry_policy`, `aws_ecr_account_setting` | Scan Every Image |
| | [`modules/aws/account-settings/ecs`](../modules/aws/account-settings/ecs) | `aws_ecs_account_setting_default` | Account Baseline |
| | [`modules/aws/account-settings/api-gateway`](../modules/aws/account-settings/api-gateway) | `aws_api_gateway_account` | API Logging |
| | [`modules/aws/account-settings/bedrock`](../modules/aws/account-settings/bedrock) | `aws_bedrock_model_invocation_logging_configuration`, `aws_bedrock_enforced_guardrail_configuration`, `aws_bedrock_foundation_model_agreement`, `aws_bedrockagentcore_token_vault_cmk` | Model Logs, Guardrail for Every Call |
| | [`modules/aws/account-settings/data-catalog`](../modules/aws/account-settings/data-catalog) | `aws_glue_data_catalog_encryption_settings`, `aws_lakeformation_data_lake_settings`, `aws_glue_resource_policy` | Encrypted Data Catalog |
| **AI** | [`modules/aws/ai/bedrock`](../modules/aws/ai/bedrock) | `aws_bedrock_guardrail`, `aws_bedrock_guardrail_version`, `aws_bedrock_guardrail_resource_policy`, `aws_bedrock_inference_profile` | Filters on by Default, KMS-encrypted |
| | [`modules/aws/ai/knowledge-base`](../modules/aws/ai/knowledge-base) | `aws_bedrockagent_knowledge_base`, `aws_bedrockagent_data_source` | KMS-encrypted, Role Only for the Named Sources |
| | [`modules/aws/ai/agentcore/gateway`](../modules/aws/ai/agentcore/gateway) | `aws_bedrockagentcore_gateway`, `aws_bedrockagentcore_gateway_target`, `aws_bedrockagentcore_policy_engine`, `aws_cloudcontrolapi_resource` | Tools for Agents behind One Address |
| | [`modules/aws/ai/agentcore/agent`](../modules/aws/ai/agentcore/agent) | `aws_bedrockagentcore_harness`, `aws_bedrockagentcore_agent_runtime`, `aws_bedrockagentcore_memory`, `aws_bedrockagentcore_online_evaluation_config` | Least-privilege Agents |
| **Analytics** | [`modules/aws/analytics/opensearch/domain`](../modules/aws/analytics/opensearch/domain) | `aws_opensearch_domain`, `aws_opensearch_domain_saml_options`, `aws_opensearch_package`, `aws_opensearch_vpc_endpoint`, `aws_opensearch_outbound_connection` | Encryption at Rest and In Transit |
| | [`modules/aws/analytics/pipeline`](../modules/aws/analytics/pipeline) | `aws_sfn_state_machine`, `aws_scheduler_schedule`, `aws_cloudwatch_event_rule`, `aws_pipes_pipe`, `aws_athena_workgroup` | Least-Privilege Pipelines |
| | [`modules/aws/analytics/glue`](../modules/aws/analytics/glue) | `aws_glue_job`, `aws_glue_crawler`, `aws_glue_connection`, `aws_glue_catalog_database`, `aws_glue_catalog_table`, `aws_glue_data_quality_ruleset`, `aws_glue_trigger` | Least-Privilege ETL |
| | [`modules/aws/analytics/athena`](../modules/aws/analytics/athena) | `aws_athena_workgroup`, `aws_athena_named_query`, `aws_athena_prepared_statement`, `aws_athena_data_catalog` | Encrypted Results |
| | [`modules/aws/analytics/lake-formation`](../modules/aws/analytics/lake-formation) | `aws_lakeformation_resource`, `aws_lakeformation_permissions`, `aws_lakeformation_lf_tag`, `aws_lakeformation_data_cells_filter`, `aws_lakeformation_opt_in` | Column and Row Access |
| | [`modules/aws/analytics/kinesis`](../modules/aws/analytics/kinesis) | `aws_kinesis_stream`, `aws_kinesis_stream_consumer`, `aws_kinesis_resource_policy` | Encrypted Streams |
| | [`modules/aws/analytics/firehose`](../modules/aws/analytics/firehose) | `aws_kinesis_firehose_delivery_stream` | Encrypted Delivery |
| | [`modules/aws/analytics/redshift`](../modules/aws/analytics/redshift) | `aws_redshiftserverless_namespace`, `aws_redshiftserverless_workgroup`, `aws_redshift_cluster`, `aws_redshift_integration`, `aws_redshift_resource_policy` | Private Data Warehouse |
| | [`modules/aws/analytics/opensearch/serverless`](../modules/aws/analytics/opensearch/serverless) | `aws_opensearchserverless_collection`, `aws_opensearchserverless_collection_group`, `aws_opensearchserverless_security_policy`, `aws_opensearchserverless_access_policy` | Private Search |
| | [`modules/aws/analytics/opensearch/ingestion`](../modules/aws/analytics/opensearch/ingestion) | `aws_osis_pipeline`, `aws_osis_pipeline_endpoint`, `aws_osis_resource_policy` | Least-Privilege Ingestion |
| **Compute** | [`modules/aws/compute/batch`](../modules/aws/compute/batch) | `aws_batch_compute_environment`, `aws_batch_job_queue`, `aws_batch_job_definition`, `aws_batch_scheduling_policy`, `aws_launch_template`, `aws_scheduler_schedule`, `aws_cloudwatch_event_rule` | One role for each job, no public address, encrypted disks and IMDSv2 on servers |
| | [`modules/aws/compute/ec2`](../modules/aws/compute/ec2) | `aws_instance`, `aws_autoscaling_group`, `aws_launch_template`, `aws_ebs_volume`, `aws_eip` | IMDSv2 only, KMS-encrypted, no SSH key, private |
| | [`modules/aws/compute/ecr`](../modules/aws/compute/ecr) | `aws_ecr_repository`, `aws_ecr_lifecycle_policy`, `aws_ecrpublic_repository`, `aws_ecr_pull_through_cache_rule` | Fixed Tags, KMS-encrypted |
| | [`modules/aws/compute/ecs`](../modules/aws/compute/ecs) | `aws_ecs_cluster`, `aws_ecs_service`, `aws_ecs_task_definition`, `aws_ecs_capacity_provider`, `aws_ecs_daemon`, `aws_appautoscaling_target` | Private, KMS-encrypted, own roles for each app |
| | [`modules/aws/compute/eks`](../modules/aws/compute/eks) | `aws_eks_cluster`, `aws_eks_node_group`, `aws_eks_addon`, `aws_eks_access_entry`, `aws_eks_pod_identity_association` | Private API, KMS-encrypted, IMDSv2, one role for each add-on and app |
| | [`modules/aws/compute/lambda`](../modules/aws/compute/lambda) | `aws_lambda_function`, `aws_lambda_alias`, `aws_lambda_event_source_mapping`, `aws_lambda_function_url`, `aws_lambda_capacity_provider`, `aws_codedeploy_deployment_group` | Private, KMS-encrypted, least privilege, no deprecated runtimes |
| | [`modules/aws/compute/lambda-microvm`](../modules/aws/compute/lambda-microvm) | `aws_lambdamicrovms_image`, `aws_lambdacore_network_connector` | A policy limited to one image, a token for each request |
| | [`modules/aws/compute/lambda-web`](../modules/aws/compute/lambda-web) | `aws_lambdaweb_function`, `aws_lambdaweb_function_revision`, `aws_lambdaweb_function_endpoint`, `aws_lambdaweb_resource_policy`, `aws_lambdacore_network_connector` | IAM signature by default |
| **Database** | [`modules/aws/database/dynamodb`](../modules/aws/database/dynamodb) | `aws_dynamodb_table`, `aws_dynamodb_resource_policy`, `aws_appautoscaling_policy`, `aws_dynamodb_kinesis_streaming_destination` | CIS DynamoDB 1.1 |
| | [`modules/aws/database/dax`](../modules/aws/database/dax) | `aws_dax_cluster`, `aws_dax_subnet_group`, `aws_dax_parameter_group` | Encrypted at rest and in transit, least privilege |
| | [`modules/aws/database/keyspaces`](../modules/aws/database/keyspaces) | `aws_keyspaces_keyspace`, `aws_keyspaces_table`, `aws_appautoscaling_policy` | KMS-encrypted, point-in-time recovery |
| | [`modules/aws/database/elasticache`](../modules/aws/database/elasticache) | `aws_elasticache_serverless_cache`, `aws_elasticache_replication_group`, `aws_elasticache_cluster`, `aws_elasticache_global_replication_group`, `aws_elasticache_user` | Encrypted, IAM login |
| | [`modules/aws/database/memorydb`](../modules/aws/database/memorydb) | `aws_memorydb_cluster`, `aws_memorydb_multi_region_cluster`, `aws_memorydb_user`, `aws_memorydb_acl` | TLS always, KMS-encrypted, IAM login |
| | [`modules/aws/database/documentdb`](../modules/aws/database/documentdb) | `aws_docdb_cluster`, `aws_docdb_cluster_instance`, `aws_docdb_cluster_snapshot`, `aws_docdb_global_cluster` | KMS-encrypted, TLS forced, deletion protection |
| | [`modules/aws/database/neptune`](../modules/aws/database/neptune) | `aws_neptune_cluster`, `aws_neptune_cluster_instance`, `aws_neptune_cluster_endpoint`, `aws_neptune_global_cluster` | KMS-encrypted, IAM login, deletion protection |
| | [`modules/aws/database/rds/instance`](../modules/aws/database/rds/instance) | `aws_db_instance`, `aws_db_parameter_group`, `aws_db_option_group`, `aws_rds_tenant_database`, `aws_rds_integration` | CIS RDS 2.3.1 - 2.3.3 |
| | [`modules/aws/database/rds/aurora`](../modules/aws/database/rds/aurora) | `aws_rds_cluster`, `aws_rds_cluster_instance`, `aws_rds_cluster_endpoint`, `aws_rds_global_cluster` | KMS-encrypted, TLS forced, deletion protection |
| | [`modules/aws/database/dsql`](../modules/aws/database/dsql) | `aws_dsql_cluster`, `aws_dsql_cluster_peering`, `aws_dsql_cluster_policy`, `aws_dsql_stream` | Private by Default |
| | [`modules/aws/database/rds/proxy`](../modules/aws/database/rds/proxy) | `aws_db_proxy`, `aws_db_proxy_default_target_group`, `aws_db_proxy_target`, `aws_db_proxy_endpoint` | Connection Resilience |
| **Hosting** | [`modules/aws/hosting/amplify`](../modules/aws/hosting/amplify) | `aws_amplify_app`, `aws_amplify_branch`, `aws_amplify_domain_association` | Static Web Hosting |
| **Integration** | [`modules/aws/integration/api-gateway/http`](../modules/aws/integration/api-gateway/http) | `aws_apigatewayv2_api`, `aws_apigatewayv2_route`, `aws_apigatewayv2_integration`, `aws_apigatewayv2_authorizer`, `aws_apigatewayv2_stage` | API Security Top 10 |
| | [`modules/aws/integration/api-gateway/rest`](../modules/aws/integration/api-gateway/rest) | `aws_api_gateway_rest_api`, `aws_api_gateway_stage`, `aws_api_gateway_domain_name`, `aws_api_gateway_usage_plan` | API Security Top 10 |
| | [`modules/aws/integration/appsync/graphql`](../modules/aws/integration/appsync/graphql) | `aws_appsync_graphql_api`, `aws_appsync_datasource`, `aws_appsync_resolver`, `aws_appsync_source_api_association` | Signed Requests by Default |
| | [`modules/aws/integration/appsync/events`](../modules/aws/integration/appsync/events) | `aws_appsync_api`, `aws_appsync_channel_namespace`, `aws_appsync_datasource` | Signed Requests by Default |
| | [`modules/aws/integration/eventbridge/rules`](../modules/aws/integration/eventbridge/rules) | `aws_cloudwatch_event_rule`, `aws_cloudwatch_event_target`, `aws_cloudwatch_event_bus`, `aws_cloudwatch_event_archive` | Events of AWS Services |
| | [`modules/aws/integration/eventbridge/event-bus`](../modules/aws/integration/eventbridge/event-bus) | `aws_eventbridgev2_event_bus`, `aws_cloudcontrolapi_resource` | Events Between Apps and Accounts |
| | [`modules/aws/integration/eventbridge/scheduler`](../modules/aws/integration/eventbridge/scheduler) | `aws_scheduler_schedule_group`, `aws_scheduler_schedule` | Work at a Time |
| | [`modules/aws/integration/eventbridge/pipe`](../modules/aws/integration/eventbridge/pipe) | `aws_pipes_pipe` | One Source to One Target |
| | [`modules/aws/integration/ses/sending`](../modules/aws/integration/ses/sending) | `aws_sesv2_email_identity`, `aws_sesv2_configuration_set`, `aws_sesv2_configuration_set_event_destination` | DKIM, SPF, DMARC |
| | [`modules/aws/integration/ses/receiving`](../modules/aws/integration/ses/receiving) | `aws_mailmanager_ingress_point`, `aws_mailmanager_traffic_policy`, `aws_mailmanager_rule_set`, `aws_mailmanager_archive` | Mail Filters and Archive |
| | [`modules/aws/integration/sns`](../modules/aws/integration/sns) | `aws_sns_topic`, `aws_sns_topic_policy`, `aws_sns_topic_subscription` | Encrypted Messages |
| | [`modules/aws/integration/sqs`](../modules/aws/integration/sqs) | `aws_sqs_queue`, `aws_sqs_queue_policy`, `aws_sqs_queue_redrive_policy`, `aws_sqs_queue_redrive_allow_policy` | Resilient Messaging |
| | [`modules/aws/integration/step-functions`](../modules/aws/integration/step-functions) | `aws_sfn_state_machine`, `aws_sfn_alias`, `aws_sfn_activity` | Orchestration Security |
| **Network** | [`modules/aws/network/load-balancer`](../modules/aws/network/load-balancer) | `aws_lb`, `aws_lb_listener`, `aws_lb_listener_rule`, `aws_lb_target_group`, `aws_lb_trust_store` | HTTPS First, Private by Default |
| | [`modules/aws/network/cloudfront`](../modules/aws/network/cloudfront) | `aws_cloudfront_distribution`, `aws_cloudfront_multitenant_distribution`, `aws_cloudfront_origin_access_control`, `aws_cloudfront_vpc_origin` | HTTPS Only, Security Headers |
| | [`modules/aws/network/client-vpn`](../modules/aws/network/client-vpn) | `aws_ec2_client_vpn_endpoint`, `aws_ec2_client_vpn_authorization_rule`, `aws_ec2_client_vpn_route` | VPN for People |
| | [`modules/aws/network/global-accelerator`](../modules/aws/network/global-accelerator) | `aws_globalaccelerator_accelerator`, `aws_globalaccelerator_listener`, `aws_globalaccelerator_endpoint_group` | Fixed Addresses, Many Regions |
| | [`modules/aws/network/ipam`](../modules/aws/network/ipam) | `aws_vpc_ipam`, `aws_vpc_ipam_pool`, `aws_vpc_ipam_pool_cidr`, `aws_vpc_ipam_pool_cidr_allocation` | Address Plan |
| | [`modules/aws/network/route53/dns-firewall`](../modules/aws/network/route53/dns-firewall) | `aws_route53_resolver_firewall_rule_group`, `aws_route53_resolver_firewall_rule`, `aws_route53_resolver_firewall_rule_group_association` | Blocks Bad Domains |
| | [`modules/aws/network/route53/profile`](../modules/aws/network/route53/profile) | `aws_route53profiles_profile`, `aws_route53profiles_association`, `aws_route53profiles_resource_association` | Central DNS |
| | [`modules/aws/network/route53/zone`](../modules/aws/network/route53/zone) | `aws_route53_zone`, `aws_route53_record`, `aws_route53_health_check`, `aws_route53_zone_association`, `aws_route53_hosted_zone_dnssec` | DNS, Failover |
| | [`modules/aws/network/route53/resolver`](../modules/aws/network/route53/resolver) | `aws_route53_resolver_endpoint`, `aws_route53_resolver_rule`, `aws_route53_resolver_query_log_config` | Hybrid DNS |
| | [`modules/aws/network/arc`](../modules/aws/network/arc) | `aws_arcregionswitch_plan`, `aws_arczonalshift_zonal_autoshift_configuration`, `aws_route53recoverycontrolconfig_cluster` | Disaster Recovery |
| | [`modules/aws/network/security-group`](../modules/aws/network/security-group) | `aws_security_group`, `aws_vpc_security_group_ingress_rule`, `aws_vpc_security_group_egress_rule` | No Rule by Default |
| | [`modules/aws/network/traffic-mirror`](../modules/aws/network/traffic-mirror) | `aws_ec2_traffic_mirror_target`, `aws_ec2_traffic_mirror_filter`, `aws_ec2_traffic_mirror_session` | Packet Analysis |
| | [`modules/aws/network/transit-gateway/hub`](../modules/aws/network/transit-gateway/hub) | `aws_ec2_transit_gateway`, `aws_ec2_transit_gateway_route_table`, `aws_ec2_transit_gateway_vpc_attachment_accepter`, `aws_ec2_transit_gateway_peering_attachment` | Network Hub |
| | [`modules/aws/network/transit-gateway/vpc-attachment`](../modules/aws/network/transit-gateway/vpc-attachment) | `aws_ec2_transit_gateway_vpc_attachment`, `aws_route` | Network Hub |
| | [`modules/aws/network/vpc`](../modules/aws/network/vpc) | `aws_vpc`, `aws_subnet`, `aws_nat_gateway`, `aws_network_acl`, `aws_flow_log` | Private Subnets, Flow Logs |
| | [`modules/aws/network/vpc-endpoint`](../modules/aws/network/vpc-endpoint) | `aws_vpc_endpoint`, `aws_ec2_instance_connect_endpoint` | Private Access |
| | [`modules/aws/network/vpc-endpoint-service`](../modules/aws/network/vpc-endpoint-service) | `aws_vpc_endpoint_service`, `aws_vpc_endpoint_service_allowed_principal` | Private Access |
| | [`modules/aws/network/vpc-lattice`](../modules/aws/network/vpc-lattice) | `aws_vpclattice_service_network`, `aws_vpclattice_service`, `aws_vpclattice_resource_gateway`, `aws_vpclattice_auth_policy` | IAM Between Services |
| | [`modules/aws/network/vpc-peering`](../modules/aws/network/vpc-peering) | `aws_vpc_peering_connection`, `aws_vpc_peering_connection_accepter`, `aws_route` | Two Networks |
| | [`modules/aws/network/vpn`](../modules/aws/network/vpn) | `aws_cloudformation_stack` (with `AWS::EC2::VPNConnection`), `aws_customer_gateway`, `aws_vpn_gateway`, `aws_vpn_concentrator` | Keys Only by Secret ARN |
| | [`modules/aws/network/waf`](../modules/aws/network/waf) | `aws_wafv2_web_acl`, `aws_wafv2_web_acl_rule`, `aws_wafv2_rule_group`, `aws_wafv2_ip_set` | OWASP Top 10 |
| **Management** | [`modules/aws/management/appconfig`](../modules/aws/management/appconfig) | `aws_appconfig_application`, `aws_appconfig_configuration_profile`, `aws_appconfig_deployment`, `aws_appconfig_environment` | Safe Changes with Rollback |
| | [`modules/aws/management/license-manager`](../modules/aws/management/license-manager) | `aws_licensemanager_license_configuration`, `aws_licensemanager_grant` | License Usage |
| | [`modules/aws/management/resource-explorer`](../modules/aws/management/resource-explorer) | `aws_resourceexplorer2_index`, `aws_resourceexplorer2_view` | Resource Search |
| | [`modules/aws/management/resource-group`](../modules/aws/management/resource-group) | `aws_resourcegroups_group`, `aws_resourcegroups_resource` | Named Resource Lists |
| **Observability** | [`modules/aws/observability/cloudwatch/alarm`](../modules/aws/observability/cloudwatch/alarm) | `aws_cloudwatch_metric_alarm`, `aws_cloudwatch_composite_alarm`, `aws_cloudwatch_alarm_mute_rule` | Alarm Coverage |
| | [`modules/aws/observability/cloudwatch/log-group`](../modules/aws/observability/cloudwatch/log-group) | `aws_cloudwatch_log_group`, `aws_cloudwatch_log_resource_policy`, `aws_cloudwatch_log_data_protection_policy` | KMS-encrypted Logs |
| | [`modules/aws/observability/cloudwatch/cross-account-observability`](../modules/aws/observability/cloudwatch/cross-account-observability) | `aws_oam_sink`, `aws_oam_sink_policy`, `aws_oam_link` | Many Accounts in One View |
| | [`modules/aws/observability/cloudwatch/dashboard`](../modules/aws/observability/cloudwatch/dashboard) | `aws_cloudwatch_dashboard`, `aws_cloudwatch_contributor_insight_rule` | Dashboards and Top-N Rules |
| | [`modules/aws/observability/cloudwatch/export`](../modules/aws/observability/cloudwatch/export) | `aws_cloudwatch_log_delivery`, `aws_cloudwatch_metric_stream` | Logs and Metrics to S3 or Firehose |
| | [`modules/aws/observability/cloudwatch/network-monitoring`](../modules/aws/observability/cloudwatch/network-monitoring) | `aws_internetmonitor_monitor`, `aws_networkmonitor_probe`, `aws_networkflowmonitor_monitor` | Network Quality |
| | [`modules/aws/observability/cloudwatch/website-monitoring`](../modules/aws/observability/cloudwatch/website-monitoring) | `aws_synthetics_canary`, `aws_synthetics_group`, `aws_rum_app_monitor` | Website Checks and Real Users |
| | [`modules/aws/observability/resilience-hub`](../modules/aws/observability/resilience-hub) | `aws_resiliencehubv2_policy`, `aws_resiliencehubv2_system`, `aws_resiliencehubv2_service`, `aws_fis_experiment_template` | Failure Assessments, Failure Tests |
| **Organization** | [`modules/aws/organization`](../modules/aws/organization) | `aws_organizations_organization`, `aws_organizations_organizational_unit`, `aws_organizations_account`, `aws_organizations_policy` | Multi-account Governance |
| **Security** | [`modules/aws/security/cognito`](../modules/aws/security/cognito) | `aws_cognito_user_pool`, `aws_cognito_user_pool_client`, `aws_cognito_identity_provider`, `aws_cognito_managed_login_branding`, `aws_cognito_risk_configuration`, `aws_cognito_identity_pool` | NIST SP 800-63B |
| | [`modules/aws/security/detective`](../modules/aws/security/detective) | `aws_detective_graph`, `aws_detective_member`, `aws_detective_organization_configuration` | Investigation |
| | [`modules/aws/security/iam/group`](../modules/aws/security/iam/group) | `aws_iam_group`, `aws_iam_group_policy`, `aws_iam_group_policy_attachment` | Least-privilege IAM |
| | [`modules/aws/security/iam/identity-center`](../modules/aws/security/iam/identity-center) | `aws_ssoadmin_permission_set`, `aws_ssoadmin_account_assignment`, `aws_identitystore_user`, `aws_identitystore_group` | Workforce Access |
| | [`modules/aws/security/iam/identity-provider`](../modules/aws/security/iam/identity-provider) | `aws_iam_openid_connect_provider`, `aws_iam_saml_provider` | Federated Access |
| | [`modules/aws/security/iam/role`](../modules/aws/security/iam/role) | `aws_iam_role`, `aws_iam_role_policy`, `aws_iam_policy`, `aws_iam_role_policy_attachment`, `aws_iam_instance_profile` | Least-privilege IAM |
| | [`modules/aws/security/iam/user`](../modules/aws/security/iam/user) | `aws_iam_user`, `aws_iam_user_group_membership`, `aws_iam_user_policy` | Least-privilege IAM |
| | [`modules/aws/security/inspector`](../modules/aws/security/inspector) | `aws_inspector2_enabler`, `aws_inspector2_member_association`, `aws_inspector2_filter` | Vulnerability Management |
| | [`modules/aws/security/kms`](../modules/aws/security/kms) | `aws_kms_key`, `aws_kms_alias`, `aws_kms_key_policy`, `aws_kms_grant`, `aws_kms_replica_key` | CIS KMS 2.8, 2.9 |
| | [`modules/aws/security/ram`](../modules/aws/security/ram) | `aws_ram_resource_share`, `aws_ram_resource_share_associations_exclusive`, `aws_ram_permission` | Multi-account Sharing |
| | [`modules/aws/security/acm`](../modules/aws/security/acm) | `aws_acm_certificate`, `aws_acm_certificate_validation`, `aws_route53_record` | TLS Certificates |
| | [`modules/aws/security/cloudtrail`](../modules/aws/security/cloudtrail) | `aws_cloudtrail` | Every Region, Files That Prove Changes |
| | [`modules/aws/security/config`](../modules/aws/security/config) | `aws_config_configuration_recorder`, `aws_config_config_rule`, `aws_config_remediation_configuration`, `aws_config_configuration_aggregator` | All Rules of a Service |
| | [`modules/aws/security/guardduty`](../modules/aws/security/guardduty) | `aws_guardduty_detector`, `aws_guardduty_detector_feature`, `aws_guardduty_malware_protection_plan` | Threat Detection |
| | [`modules/aws/security/macie`](../modules/aws/security/macie) | `aws_macie2_account`, `aws_macie2_classification_job` | Personal Data |
| | [`modules/aws/security/secrets-manager`](../modules/aws/security/secrets-manager) | `aws_secretsmanager_secret`, `aws_secretsmanager_secret_policy`, `aws_secretsmanager_secret_rotation` | CIS Secrets 1.1 |
| | [`modules/aws/security/security-hub`](../modules/aws/security/security-hub) | `aws_cloudcontrolapi_resource` (`AWS::SecurityHub::HubV2`), `aws_securityhub_aggregator_v2`, `aws_securityhub_automation_rule_v2` | Central Findings |
| | [`modules/aws/security/security-lake`](../modules/aws/security/security-lake) | `aws_securitylake_data_lake`, `aws_securitylake_aws_log_source`, `aws_securitylake_custom_log_source`, `aws_securitylake_subscriber` | Central Security Logs |
| | [`modules/aws/security/ssm/parameter-store`](../modules/aws/security/ssm/parameter-store) | `aws_ssm_parameter` | CIS Secrets 1.1 |
| | [`modules/aws/security/ssm/patching`](../modules/aws/security/ssm/patching) | `aws_ssm_association`, `aws_ssm_patch_baseline` | Patch Baseline |
| | [`modules/aws/security/ssm/node-management`](../modules/aws/security/ssm/node-management) | `aws_ssm_document`, `aws_ssm_association`, `aws_ssm_maintenance_window`, `aws_ssm_resource_data_sync` | Commands Without SSH |
| | [`modules/aws/security/verified-permissions`](../modules/aws/security/verified-permissions) | `aws_verifiedpermissions_policy_store`, `aws_verifiedpermissions_policy`, `aws_verifiedpermissions_identity_source` | Application Authorization |
| **Storage** | [`modules/aws/storage/efs`](../modules/aws/storage/efs) | `aws_efs_file_system`, `aws_efs_mount_target`, `aws_efs_access_point`, `aws_efs_replication_configuration` | CIS EFS 1.1 |
| | [`modules/aws/storage/s3/express`](../modules/aws/storage/s3/express) | `aws_s3_directory_bucket`, `aws_s3_bucket_policy`, `aws_s3_access_point`, `aws_s3control_directory_bucket_access_point_scope` | Encrypted Fast Storage |
| | [`modules/aws/storage/s3/files`](../modules/aws/storage/s3/files) | `aws_s3files_file_system`, `aws_s3files_mount_target`, `aws_s3files_access_point`, `aws_s3files_file_system_policy` | Encrypted Files |
| | [`modules/aws/storage/s3/multi-region-access-point`](../modules/aws/storage/s3/multi-region-access-point) | `aws_s3control_multi_region_access_point`, `aws_s3control_multi_region_access_point_policy`, `aws_s3control_multi_region_access_point_routes` | Failover over Regions |
| | [`modules/aws/storage/s3/standard`](../modules/aws/storage/s3/standard) | `aws_s3_bucket`, `aws_s3_bucket_policy`, `aws_s3_bucket_lifecycle_configuration`, `aws_s3_bucket_replication_configuration`, `aws_s3_access_point` | CIS S3 2.1 |
| | [`modules/aws/storage/s3/table`](../modules/aws/storage/s3/table) | `aws_s3tables_table_bucket`, `aws_s3tables_namespace`, `aws_s3tables_table`, `aws_s3tables_table_bucket_replication` | Encrypted Tables |
| | [`modules/aws/storage/s3/vector`](../modules/aws/storage/s3/vector) | `aws_s3vectors_vector_bucket`, `aws_s3vectors_index` | Encrypted Vectors |

---

## 2. Mandatory Cryptographic Key Governance (KMS CMK)

The KMS rules (encryption on by default with the caller's key, `encryption` to choose the AWS key or turn
it off, no key created by a service module, the inline key check) are written once in
[standard section 3.3](module-standard/03-baseline-features.md#33-kms). SQS specifics are in
[the module README](../modules/aws/integration/sqs/README.md) and log groups in
[standard section 3.7](module-standard/03-baseline-features.md#37-logging). Module-specific notes:

1. **Annual Key Rotation**: Symmetric customer managed keys provisioned via `modules/aws/security/kms` enforce automated annual rotation (`rotation` defaults to on, 365 days, for symmetric encryption keys). Asymmetric, HMAC and key-agreement keys have rotation off (standard 3.3).
2. **S3 Bucket Key Optimization**: S3 buckets enforce S3 Bucket Keys (`bucket_key_enabled = true`), reducing AWS KMS API request costs by up to 99% for high-throughput operations.

---

## 3. CIS Security & Network Hardening Baselines

1. **IMDSv2 Enforced**: EKS compute instances and EC2 launch templates strictly enforce `http_tokens = "required"` and `http_put_response_hop_limit = 1` to prevent SSRF credential harvesting.
2. **TLS 1.2+ Enforced**:
   - S3 bucket policies inject explicit `Deny` statements for `aws:SecureTransport = false` and `s3:TlsVersion < 1.2`.
   - Application Load Balancers enforce `ELBSecurityPolicy-TLS13-1-2-2021-06`.
   - CloudFront distributions enforce `minimum_protocol_version = "TLSv1.2_2021"`.
   - EFS file systems enforce in-transit TLS transport policies.
3. **Private-by-Default Networking**:
   - RDS and Aurora databases are private by default and always force TLS.
   - ElastiCache clusters are isolated in private database subnets with in-transit TLS encryption.
   - EKS control plane API server endpoints require explicit private access configuration.
4. **Fail-Safe Immutability**:
   - RDS, Aurora, DSQL, DocumentDB and Neptune databases have deletion protection on by default.
   - S3 buckets keep old versions of files for 30 days by default.
   - VPC flow logs are on by default, kept for 3 days in a KMS-encrypted CloudWatch log group.

---

## 4. Resource Naming & Tagging Standards

Every module implements deterministic naming and centralized tagging via `locals.tf`:

### Resource Naming Formula

```hcl
${var.application}-${var.environment}-${var.name}
```

*(If `var.name` is null or empty, resources resolve cleanly to `${var.application}-${var.environment}`)*.

### Standard Tags

All resources automatically inherit the following tags merged with any user-provided `var.tags`:

- `Application`: Name of the system or application service.
- `Environment`: Target deployment tier (`dev`, `staging`, `prod`, validated via regex `^[a-z0-9-]+$`).
- `Name`: Full rendered resource name.

---

## 5. End-to-End Native Terraform Composition

The following complete configuration demonstrates how to compose the categorized modules into a secure, multi-tier production stack:

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

provider "aws" {
  region = "us-west-2"
}

# 1. Primary Encryption Key (Security)
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = "core"
  environment             = "prod"
  name                    = "primary"
  description             = "Primary customer managed key for core production stack"
  deletion_window_in_days = 30
}

# 2. Network Infrastructure (Network)
module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "core"
  environment = "prod"
  name        = "network"

  cidr_block  = "10.0.0.0/16"
  kms_key_arn = module.kms.arn
  nat         = { mode = "regional" }

  subnets = {
    public   = { type = "public", cidr_blocks = { us-west-2a = "10.0.1.0/24", us-west-2b = "10.0.2.0/24", us-west-2c = "10.0.3.0/24" } }
    app      = { type = "private", cidr_blocks = { us-west-2a = "10.0.10.0/24", us-west-2b = "10.0.20.0/24", us-west-2c = "10.0.30.0/24" } }
    database = { type = "isolated", cidr_blocks = { us-west-2a = "10.0.100.0/24", us-west-2b = "10.0.200.0/24", us-west-2c = "10.0.210.0/24" } }
  }
}

# 3. Encrypted Object Storage (Storage)
module "app_storage" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "core"
  environment = "prod"
  name        = "app-data"

  kms_key_arn = module.kms.arn
}

# 4. Managed Relational Database (Database)
module "db_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "core"
  environment = "prod"
  name        = "db"
  description = "Database of the app"
  vpc_id      = module.vpc.id
}

module "db" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application = "core"
  environment = "prod"
  name        = "app-db"

  engine             = "postgres"
  engine_version     = "17"
  instance_class     = "db.r7g.large"
  multi_az           = true
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = [module.db_security_group.id]
  kms_key_arn        = module.kms.arn
  master_user        = { name = "dbadmin", secret_arn = var.db_secret_arn }
  storage            = { size_gb = 100, max_size_gb = 500 }
  logs               = { create = true }
}

# 5. Containerized Compute Workload (Compute)
module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "core"
  environment = "prod"
  name        = "app"
  description = "Containers of the app"
  vpc_id      = module.vpc.id
}

module "ecs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecs?ref=<version>"

  application = "core"
  environment = "prod"
  name        = "cluster"

  kms_key_arn = module.kms.arn
  network     = { subnet_ids = module.vpc.subnet_ids["app"], security_group_ids = [module.app_security_group.id] }

  services = {
    api = {
      image      = "111122223333.dkr.ecr.us-west-2.amazonaws.com/api:1.2.0"
      port       = 8080
      vcpus      = 1
      memory_mib = 2048
      copies     = { min = 3, max = 10 }
      environment_variables = {
        DB_HOST   = module.db.endpoint
        S3_BUCKET = module.app_storage.bucket_name
      }
    }
  }
}

# 6. Safe Direct Resource: Route53 Private DNS Record
resource "aws_route53_record" "db_internal" {
  zone_id = "Z0123456789ABCDEF012"
  name    = "db.internal.company.com"
  type    = "CNAME"
  ttl     = 300
  records = [module.db.endpoint]
}
```

---

## 6. Terragrunt AWS Architecture

To achieve maximum simplicity, maintainability, and zero code duplication across environments (`dev`, `qa`, `prod`), this module library is designed to be orchestrated using this **Terragrunt architecture**:

- A single canonical Terraform composition stack in **`resources/`**.
- A master **`root.hcl`** managing remote state and provider generation.
- Thin environment directories (**`dev/`**, **`qa/`**, **`prod/`**) that invoke `..//resources` with environment-specific inputs.

```text
infra-live/
├── root.hcl                          # Root Terragrunt configuration (remote state & provider generator)
├── resources/                        # Single canonical Terraform composition layer
│   ├── load_balancer.tf              # Calls modules/aws/network/load-balancer
│   ├── cognito.tf                    # Calls modules/aws/security/cognito
│   ├── ecs.tf                        # Calls modules/aws/compute/ecs
│   ├── iam.tf                        # Safe direct resources (roles, policies)
│   ├── kms.tf                        # Calls modules/aws/security/kms
│   ├── rds.tf                        # Calls modules/aws/database/rds/instance
│   ├── route53.tf                    # Safe direct resources (DNS records)
│   ├── s3.tf                         # Calls modules/aws/storage/s3/standard
│   ├── vpc.tf                        # Calls modules/aws/network/vpc
│   ├── variables.tf                  # Parameterized environment variables
│   └── outputs.tf                    # Stack outputs
├── dev/
│   └── terragrunt.hcl                # Invocates resources/ with dev inputs
├── qa/
│   └── terragrunt.hcl                # Invocates resources/ with qa inputs
└── prod/
    └── terragrunt.hcl                # Invocates resources/ with prod inputs
```

### 6.1. Master Root Configuration: `root.hcl`

The root `root.hcl` manages S3 remote state storage with DynamoDB state locking and automatically generates standardized provider configurations across all sibling environment directories:

```hcl
# root.hcl
remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket         = "company-tf-state-storage-prod"
    key            = "${path_relative_to_include()}/terraform.tfstate"
    region         = "us-east-2"
    encrypt        = true
    kms_key_id     = "arn:aws:kms:us-east-2:123456789012:key/company-global-state-key"
    dynamodb_table = "company-tf-locks"
  }
}

generate "provider" {
  path      = "provider_override.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

provider "aws" {
  region = "us-east-2"
  default_tags {
    tags = {
      Orchestrator = "Terragrunt"
      Repository   = "infra-live"
      Environment  = "${path_relative_to_include()}"
    }
  }
}
EOF
}
```

---

### 6.2. The Canonical Composition Layer: `resources/`

The `resources/` directory wires together the modular building blocks from `modules/aws/` and adds safe direct resources (IAM policies, DNS records).

#### `resources/kms.tf`

```hcl
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "primary"
  description             = "KMS CMK for ${var.application}-${var.environment}"
  deletion_window_in_days = 30
}
```

#### `resources/vpc.tf`

```hcl
module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "network"
  cidr_block  = var.vpc_cidr
  subnets     = var.subnets
  nat         = { mode = "regional" }
  kms_key_arn = module.kms.arn

  flow_logs = {
    cloudwatch = { retention_in_days = var.log_retention_days }
  }
}
```

#### `resources/rds.tf`

```hcl
module "db_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "db"
  description = "Database of the app"
  vpc_id      = module.vpc.id
}

module "rds" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "db"

  engine                = "postgres"
  engine_version        = "17"
  instance_class        = var.db_instance_class
  multi_az              = var.db_multi_az
  subnet_ids            = module.vpc.subnet_ids["database"]
  security_group_ids    = [module.db_security_group.id]
  kms_key_arn           = module.kms.arn
  master_user           = { name = "dbadmin", secret_arn = var.db_secret_arn }
  storage               = { size_gb = var.db_size_gb, max_size_gb = var.db_max_size_gb }
  backup_retention_days = var.db_backup_retention_days

  logs = {
    create         = true
    retention_days = var.log_retention_days
  }
}
```

---

### 6.3. Environment Invocations: `dev/`, `qa/`, `prod/`

#### `dev/terragrunt.hcl`

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::https://github.com/contoso-corporation/infra-live.git//resources?ref=1.0.0"
}

inputs = {
  application = "company"
  environment = "dev"

  vpc_cidr = "10.10.0.0/16"

  subnets = {
    public   = { type = "public", cidr_blocks = { us-east-2a = "10.10.1.0/24", us-east-2b = "10.10.2.0/24" } }
    app      = { type = "private", cidr_blocks = { us-east-2a = "10.10.10.0/24", us-east-2b = "10.10.20.0/24" } }
    database = { type = "isolated", cidr_blocks = { us-east-2a = "10.10.100.0/24", us-east-2b = "10.10.200.0/24" } }
  }

  db_instance_class        = "db.t4g.medium"
  db_multi_az              = false
  db_size_gb               = 20
  db_max_size_gb           = 100
  db_secret_arn            = "arn:aws:secretsmanager:us-east-2:111122223333:secret:company-dev-db-AbCdEf"
  db_backup_retention_days = 7

  log_retention_days = 7
}
```

#### `prod/terragrunt.hcl`

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::https://github.com/contoso-corporation/infra-live.git//resources?ref=1.0.0"
}

inputs = {
  application = "company"
  environment = "prod"

  vpc_cidr = "10.0.0.0/16"

  subnets = {
    public   = { type = "public", cidr_blocks = { us-east-2a = "10.0.1.0/24", us-east-2b = "10.0.2.0/24", us-east-2c = "10.0.3.0/24" } }
    app      = { type = "private", cidr_blocks = { us-east-2a = "10.0.10.0/24", us-east-2b = "10.0.20.0/24", us-east-2c = "10.0.30.0/24" } }
    database = { type = "isolated", cidr_blocks = { us-east-2a = "10.0.100.0/24", us-east-2b = "10.0.200.0/24", us-east-2c = "10.0.210.0/24" } }
  }

  db_instance_class        = "db.r7g.xlarge"
  db_multi_az              = true
  db_size_gb               = 100
  db_max_size_gb           = 1000
  db_secret_arn            = "arn:aws:secretsmanager:us-east-2:111122223333:secret:company-prod-db-AbCdEf"
  db_backup_retention_days = 35

  log_retention_days = 90
}
```
