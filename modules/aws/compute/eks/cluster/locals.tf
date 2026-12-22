locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # EKS fixes this name (G7): it writes control-plane logs here and creates the group itself if absent.
  log_group_name = "/aws/eks/${local.rendered_name}/cluster"

  # storage/backup inputs. The selection names the cluster ARN built from its name, so it is known at
  # plan; AWS Backup resolves it when a job starts.
  cluster_arn = "arn:${data.aws_partition.current.partition}:eks:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cluster/${local.rendered_name}"

  backup_vault = {
    create = var.backup.vault == "create"
    arn    = var.backup.vault_arn
  }

  backup_rules = {
    daily = {
      schedule  = var.backup.schedule
      lifecycle = { delete_after = var.backup.retention_days }
      copy_actions = {
        for arn in compact([var.backup.copy_to_vault_arn]) : "copy" => {
          destination_vault_arn = arn
          lifecycle             = { delete_after = var.backup.retention_days }
        }
      }
    }
  }

  backup_selections = {
    eks = { resources = [local.cluster_arn] }
  }

  private_ipv4_blocks = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]

  # Control-plane subnets cannot be in these AZ IDs (EKS network requirements page).
  unsupported_az_ids = ["use1-az3", "usw1-az2", "cac1-az3"]

  subnet_az_ids = distinct([for subnet in data.aws_subnet.this : subnet.availability_zone_id])

  vpc_ipv4_cidrs = distinct(concat([data.aws_vpc.this.cidr_block], [for association in data.aws_vpc.this.cidr_block_associations : association.cidr_block]))

  # Two IPv4 CIDRs overlap exactly when one contains the other; a contains b when b's prefix is at least
  # a's and b's address masked to a's prefix is a's network.
  service_cidr_overlaps = var.kubernetes.service_ipv4_cidr == null ? [] : [
    for cidr in local.vpc_ipv4_cidrs : cidr
    if(
      tonumber(split("/", var.kubernetes.service_ipv4_cidr)[1]) >= tonumber(split("/", cidr)[1]) &&
      cidrsubnet("${split("/", var.kubernetes.service_ipv4_cidr)[0]}/${split("/", cidr)[1]}", 0, 0) == cidrsubnet(cidr, 0, 0)
      ) || (
      tonumber(split("/", cidr)[1]) >= tonumber(split("/", var.kubernetes.service_ipv4_cidr)[1]) &&
      cidrsubnet("${split("/", cidr)[0]}/${split("/", var.kubernetes.service_ipv4_cidr)[1]}", 0, 0) == var.kubernetes.service_ipv4_cidr
    )
  ]

  access_policy_associations = {
    for association in flatten([
      for entry_key, entry in var.access.entries : [
        for policy_key, policy in entry.policies : {
          key        = "${entry_key}/${policy_key}"
          entry_key  = entry_key
          policy_arn = policy.policy_arn
          scope_type = policy.scope_type
          namespaces = policy.namespaces
        }
      ]
    ]) : association.key => association
  }

  # Standard-tier etcd limit is 8 GB, read as 10^9 bytes (O7); the alarm fires at 75 %.
  alarm_definitions = {
    apiserver_5xx = {
      metric_name         = "apiserver_request_total_5XX"
      statistic           = "Sum"
      threshold           = 1
      evaluation_periods  = 5
      datapoints_to_alarm = 3
      treat_missing_data  = "notBreaching"
      description         = "The Kubernetes API servers returned 5XX responses in 3 of the last 5 minutes. Check the cluster health in the EKS console and AWS Health, then the api and audit control-plane logs for the failing requests (often admission webhooks or etcd pressure)."
    }
    apiserver_throttled_429 = {
      metric_name         = "apiserver_request_total_429"
      statistic           = "Sum"
      threshold           = 1
      evaluation_periods  = 5
      datapoints_to_alarm = 3
      treat_missing_data  = "notBreaching"
      description         = "The Kubernetes API servers throttled requests (HTTP 429) in 3 of the last 5 minutes. Find the noisy clients by user agent in the audit log and reduce their request rate or tune API Priority and Fairness."
    }
    scheduler_errors = {
      metric_name         = "scheduler_schedule_attempts_ERROR"
      statistic           = "Sum"
      threshold           = 1
      evaluation_periods  = 5
      datapoints_to_alarm = 3
      treat_missing_data  = "notBreaching"
      description         = "The Kubernetes scheduler failed internally in 3 of the last 5 minutes. Check the scheduler control-plane log and the API server health; open an AWS Support case if it persists."
    }
    unschedulable_pods = {
      metric_name         = "scheduler_pending_pods_UNSCHEDULABLE"
      statistic           = "Sum"
      threshold           = 1
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      treat_missing_data  = "notBreaching"
      description         = "Pods stayed unschedulable for 5 minutes. Check node group capacity (maximum size), taints and tolerations, Pod resource requests and the cluster autoscaler."
    }
    etcd_db_in_use = {
      metric_name         = "etcd_mvcc_db_total_size_in_use_in_bytes"
      statistic           = "Maximum"
      threshold           = 6000000000
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      treat_missing_data  = "missing"
      description         = "The etcd database is above 75 percent of the 8 GB standard control-plane limit; at the limit the cluster turns read-only. Delete unused objects (old events, finished Jobs, unused ConfigMaps, Secrets and custom resources) and find the namespaces that create them."
    }
  }

  # The AWS/EKS dimension name is not stated in the EKS docs (O6); ClusterName is the assumed name.
  alarms = {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      namespace           = "AWS/EKS"
      metric_name         = alarm.metric_name
      dimensions          = { ClusterName = aws_eks_cluster.this.name }
      statistic           = alarm.statistic
      period              = 60
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      evaluation_periods  = alarm.evaluation_periods
      datapoints_to_alarm = alarm.datapoints_to_alarm
      treat_missing_data  = alarm.treat_missing_data
    }
    if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
