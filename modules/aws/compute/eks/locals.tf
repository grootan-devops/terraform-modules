locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  short_name    = length(local.rendered_name) <= 40 ? local.rendered_name : "${substr(local.rendered_name, 0, 31)}-${substr(sha256(local.rendered_name), 0, 8)}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id  = data.aws_caller_identity.current.account_id
  partition   = data.aws_partition.current.partition
  region      = data.aws_region.current.region
  cluster_arn = "arn:${local.partition}:eks:${local.region}:${local.account_id}:cluster/${local.rendered_name}"
  aws_policy  = "arn:${local.partition}:iam::aws:policy"

  cluster_security_group_id = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id

  permission_policies = {
    cluster_admin = "AmazonEKSClusterAdminPolicy"
    admin         = "AmazonEKSAdminPolicy"
    edit          = "AmazonEKSEditPolicy"
    view          = "AmazonEKSViewPolicy"
    admin_view    = "AmazonEKSAdminViewPolicy"
  }

  access_permissions = merge([
    for label, entry in var.access : {
      for permission, namespaces in entry.permissions : "${label}/${permission}" => { label = label, permission = permission, namespaces = namespaces }
    }
  ]...)

  node_groups = {
    for name, group in var.node_groups : name => merge(group, {
      arm        = can(regex("^(a1|[a-z]+[0-9]+g[a-z]*)\\.", group.instance_types[0]))
      windows    = startswith(coalesce(group.ami_type, "-"), "WINDOWS")
      bottle     = startswith(coalesce(group.ami_type, "-"), "BOTTLEROCKET")
      encryption = coalesce(group.disk.encryption, var.encryption)
      disk_key   = coalesce(group.disk.encryption, var.encryption) == "customer_key" ? (group.disk.kms_key_arn != null ? group.disk.kms_key_arn : var.kms_key_arn) : null
    })
  }

  node_disks = {
    for name, group in local.node_groups : name => concat(
      group.bottle ? [{ device = "/dev/xvda", size = null, snapshot = null }] : [],
      [{ device = coalesce(group.disk.device_name, group.bottle ? "/dev/xvdb" : group.windows ? "/dev/sda1" : "/dev/xvda"), size = group.disk.size != null ? group.disk.size : group.disk.snapshot_id != null ? null : group.windows ? 50 : 20, snapshot = group.disk.snapshot_id }],
    )
  }

  cluster_policies = concat(
    ["${local.aws_policy}/AmazonEKSClusterPolicy"],
    anytrue([for group in values(local.node_groups) : group.windows]) ? ["${local.aws_policy}/AmazonEKSVPCResourceController"] : [],
  )

  own_node_role = var.node_role == null ? false : length(var.node_role.managed_policy_arns) == 0
  node_role_arn = local.own_node_role ? var.node_role.arn : one(module.node_role[*].arn)

  addon_catalog = {
    vpc_cni              = { name = "vpc-cni", on = true, stage = "first", service_accounts = ["aws-node"] }
    kube_proxy           = { name = "kube-proxy", on = true, stage = "first", service_accounts = [] }
    pod_identity_agent   = { name = "eks-pod-identity-agent", on = true, stage = "first", service_accounts = [] }
    coredns              = { name = "coredns", on = true, stage = "main", service_accounts = [] }
    ebs                  = { name = "aws-ebs-csi-driver", on = true, stage = "main", service_accounts = ["ebs-csi-controller-sa"] }
    snapshot_controller  = { name = "snapshot-controller", on = true, stage = "main", service_accounts = [] }
    node_monitoring      = { name = "eks-node-monitoring-agent", on = true, stage = "main", service_accounts = [] }
    s3                   = { name = "aws-mountpoint-s3-csi-driver", on = false, stage = "main", service_accounts = ["s3-csi-driver-sa"] }
    efs                  = { name = "aws-efs-csi-driver", on = false, stage = "main", service_accounts = ["efs-csi-controller-sa", "efs-csi-node-sa"] }
    fsx                  = { name = "aws-fsx-csi-driver", on = false, stage = "main", service_accounts = ["fsx-csi-controller-sa"] }
    instance_store       = { name = "aws-ec2-local-instance-store-csi-driver", on = false, stage = "main", service_accounts = [] }
    secrets_store        = { name = "aws-secrets-store-csi-driver-provider", on = false, stage = "main", service_accounts = [] }
    cert_manager         = { name = "cert-manager", on = false, stage = "main", service_accounts = ["cert-manager"] }
    cloudwatch           = { name = "amazon-cloudwatch-observability", on = false, stage = "main", service_accounts = ["cloudwatch-agent"] }
    network_flow_monitor = { name = "aws-network-flow-monitoring-agent", on = false, stage = "main", service_accounts = ["aws-network-flow-monitor-agent-service-account"] }
    guardduty            = { name = "aws-guardduty-agent", on = false, stage = "main", service_accounts = [] }
    sriov_metrics        = { name = "sriov-network-metrics-exporter", on = false, stage = "main", service_accounts = [] }
    metrics_server       = { name = "metrics-server", on = false, stage = "main", service_accounts = [] }
    private_ca           = { name = "aws-privateca-connector-for-kubernetes", on = false, stage = "last", service_accounts = ["aws-privateca-issuer"] }
    adot                 = { name = "adot", on = false, stage = "last", service_accounts = [] }
  }

  addons = {
    for key in distinct(concat([for name, addon in local.addon_catalog : name if addon.on], keys(var.addons))) : key => {
      name             = try(local.addon_catalog[key].name, key)
      stage            = try(local.addon_catalog[key].stage, "main")
      version          = try(coalesce(var.addons[key].version), "default")
      configuration    = try(jsondecode(var.addons[key].configuration), {})
      service_accounts = setunion(try(local.addon_catalog[key].service_accounts, []), try(var.addons[key].service_accounts, []))
      namespace        = contains(keys(var.addons), key) ? var.addons[key].namespace : null
      preserve         = contains(keys(var.addons), key) ? var.addons[key].preserve : false
      managed          = concat(lookup(local.addon_managed_policies, key, []), contains(keys(var.addons), key) ? var.addons[key].managed_policy_arns : [])
      inline           = contains(keys(var.addons), key) ? var.addons[key].inline_policies : {}
    } if try(var.addons[key].enabled, true)
  }

  addon_managed_policies = {
    vpc_cni              = var.ip_family == "ipv4" ? ["${local.aws_policy}/AmazonEKS_CNI_Policy"] : []
    ebs                  = ["${local.aws_policy}/AmazonEBSCSIDriverEKSClusterScopedPolicy"]
    cloudwatch           = ["${local.aws_policy}/CloudWatchAgentServerPolicy", "${local.aws_policy}/AWSXrayWriteOnlyAccess"]
    network_flow_monitor = ["${local.aws_policy}/CloudWatchNetworkFlowMonitorAgentPublishPolicy"]
  }

  ebs_key_arns = concat(var.encryption == "customer_key" ? [var.kms_key_arn] : [], contains(keys(var.addons), "ebs") ? var.addons["ebs"].kms_key_arns : [])

  addon_statements = {
    vpc_cni = var.ip_family == "ipv4" ? [] : [
      {
        Sid      = "GiveAddresses"
        Effect   = "Allow"
        Action   = ["ec2:AssignIpv6Addresses", "ec2:DescribeInstances", "ec2:DescribeTags", "ec2:DescribeNetworkInterfaces", "ec2:DescribeInstanceTypes", "ec2:DescribeSubnets"]
        Resource = ["*"]
      },
      {
        Sid      = "TagNetworkCards"
        Effect   = "Allow"
        Action   = ["ec2:CreateTags"]
        Resource = ["arn:${local.partition}:ec2:*:*:network-interface/*"]
      },
    ]

    ebs = flatten([
      for arns in [local.ebs_key_arns] : [
        {
          Sid      = "UseDiskKeys"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:GenerateDataKeyWithoutPlaintext"]
          Resource = arns
        },
        {
          Sid       = "LetDisksUseKeys"
          Effect    = "Allow"
          Action    = ["kms:CreateGrant"]
          Resource  = arns
          Condition = { Bool = { "kms:GrantIsForAWSResource" = "true" } }
        },
      ] if length(arns) > 0
    ])

    s3 = flatten([
      for label, bucket in try(var.addons["s3"].buckets, {}) : [
        for statement in [
          {
            on       = true
            Action   = ["s3:ListBucket"]
            Resource = [bucket.arn]
            Condition = {
              StringLike = { "s3:prefix" = bucket.prefix == "" ? ["*"] : ["${bucket.prefix}*"] }
            }
          },
          {
            on        = true
            Action    = concat(["s3:GetObject"], bucket.write ? ["s3:PutObject", "s3:AbortMultipartUpload", "s3:DeleteObject"] : [])
            Resource  = ["${bucket.arn}/${bucket.prefix}*"]
            Condition = { StringLike = {} }
          },
          {
            on        = bucket.kms_key_arn != null
            Action    = concat(["kms:Decrypt"], bucket.write ? ["kms:GenerateDataKey"] : [])
            Resource  = bucket.kms_key_arn[*]
            Condition = { StringLike = { "kms:ViaService" = ["s3.*.${data.aws_partition.current.dns_suffix}"] } }
          },
          ] : {
          Effect    = "Allow"
          Action    = statement.Action
          Resource  = statement.Resource
          Condition = { for operator, values in statement.Condition : operator => values if length(values) > 0 }
        } if statement.on
      ]
    ])

    efs = [
      for arns in [try(var.addons["efs"].file_system_arns, [])] : {
        find = {
          Sid      = "FindFileSystems"
          Effect   = "Allow"
          Action   = ["elasticfilesystem:DescribeAccessPoints", "elasticfilesystem:DescribeFileSystems", "elasticfilesystem:DescribeMountTargets", "ec2:DescribeAvailabilityZones"]
          Resource = ["*"]
        }
        mount = {
          Sid      = "MountFileSystems"
          Effect   = "Allow"
          Action   = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"]
          Resource = arns
        }
        create = {
          Sid       = "CreateAccessPoints"
          Effect    = "Allow"
          Action    = ["elasticfilesystem:CreateAccessPoint"]
          Resource  = arns
          Condition = { Null = { "aws:RequestTag/efs.csi.aws.com/cluster" = "false" } }
        }
        tag = {
          Sid       = "TagNewAccessPoints"
          Effect    = "Allow"
          Action    = ["elasticfilesystem:TagResource"]
          Resource  = concat(arns, ["arn:${local.partition}:elasticfilesystem:${local.region}:${local.account_id}:access-point/*"])
          Condition = { StringEquals = { "elasticfilesystem:CreateAction" = "CreateAccessPoint" } }
        }
        delete = {
          Sid       = "DeleteOwnAccessPoints"
          Effect    = "Allow"
          Action    = ["elasticfilesystem:DeleteAccessPoint"]
          Resource  = ["arn:${local.partition}:elasticfilesystem:${local.region}:${local.account_id}:access-point/*"]
          Condition = { Null = { "aws:ResourceTag/efs.csi.aws.com/cluster" = "false" } }
        }
      } if length(arns) > 0
    ]

    fsx = [
      {
        Sid      = "FindFileSystems"
        Effect   = "Allow"
        Action   = ["fsx:DescribeFileSystems"]
        Resource = ["*"]
      },
      {
        Sid      = "GrowFileSystems"
        Effect   = "Allow"
        Action   = ["fsx:UpdateFileSystem"]
        Resource = try(var.addons["fsx"].file_system_arns, [])
      },
    ]

    private_ca = [
      {
        Sid      = "IssueCertificates"
        Effect   = "Allow"
        Action   = ["acm-pca:DescribeCertificateAuthority", "acm-pca:GetCertificate", "acm-pca:IssueCertificate"]
        Resource = try(var.addons["private_ca"].certificate_authority_arns, [])
      },
    ]
  }

  addon_policy_documents = {
    vpc_cni    = jsonencode({ Version = "2012-10-17", Statement = local.addon_statements.vpc_cni })
    ebs        = jsonencode({ Version = "2012-10-17", Statement = local.addon_statements.ebs })
    s3         = jsonencode({ Version = "2012-10-17", Statement = local.addon_statements.s3 })
    efs        = jsonencode({ Version = "2012-10-17", Statement = flatten([for group in local.addon_statements.efs : [group.find, group.mount, group.create, group.tag, group.delete]]) })
    fsx        = jsonencode({ Version = "2012-10-17", Statement = local.addon_statements.fsx })
    private_ca = jsonencode({ Version = "2012-10-17", Statement = local.addon_statements.private_ca })
  }

  addon_own_policies = setunion(["s3", "efs", "fsx", "private_ca"], var.ip_family == "ipv6" ? ["vpc_cni"] : [], length(local.ebs_key_arns) > 0 ? ["ebs"] : [])

  addon_roles = {
    for key, addon in local.addons : key => {
      service_accounts = addon.service_accounts
      managed          = addon.managed
      inline = merge(
        { for name, policy in addon.inline : name => { json = policy } },
        { for name in ["module"] : name => { json = local.addon_policy_documents[key] } if contains(local.addon_own_policies, key) },
      )
    } if length(addon.managed) + length(addon.inline) > 0 || contains(local.addon_own_policies, key)
  }

  ebs_defaults = {
    controller = { k8sTagClusterId = local.rendered_name }
    node       = { hostNetwork = true }
  }

  addon_settings = {
    for key, addon in local.addons : key => {
      name      = addon.name
      namespace = addon.namespace
      preserve  = addon.preserve
      version   = startswith(addon.version, "v") ? addon.version : data.aws_eks_addon_version.this[key].version
      values = key == "ebs" ? jsonencode(merge(addon.configuration, {
        for section, defaults in local.ebs_defaults : section => merge(defaults, try(addon.configuration[section], {}))
      })) : length(addon.configuration) > 0 ? jsonencode(addon.configuration) : null
      service_accounts = contains(keys(local.addon_roles), key) ? local.addon_roles[key].service_accounts : []
    }
  }

  app_roles = { for label, app in var.apps : label => app if app.role == null }

  app_statements = {
    for label, app in local.app_roles : label => merge(
      { for arns in [app.secret_arns] : "ReadSecrets" => { actions = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"], resources = arns } if length(arns) > 0 },
      { for arns in [app.parameter_arns] : "ReadParameters" => { actions = ["ssm:GetParameters", "ssm:GetParameter"], resources = arns } if length(arns) > 0 },
      { for arns in [app.kms_key_arns] : "ReadWithKeys" => { actions = ["kms:Decrypt"], resources = arns } if length(arns) > 0 },
      { for arn in app.target_role_arn[*] : "UseTargetRole" => { actions = ["sts:AssumeRole", "sts:TagSession"], resources = [arn] } },
    )
  }

  capabilities = {
    for key, capability in {
      argocd = { type = "ARGOCD", input = var.capabilities.argocd, managed = try(var.capabilities.argocd.managed_policy_arns, []), inline = try(var.capabilities.argocd.inline_policies, {}) }
      ack    = { type = "ACK", input = var.capabilities.ack, managed = try(var.capabilities.ack.managed_policy_arns, []), inline = try(var.capabilities.ack.inline_policies, {}) }
      kro    = { type = "KRO", input = var.capabilities.kro, managed = [], inline = {} }
    } : key => { type = capability.type, managed = capability.managed, inline = capability.inline } if capability.input != null
  }

  capability_managed = merge([for key, capability in local.capabilities : { for index, arn in capability.managed : "${key}/${index}" => { key = key, arn = arn } }]...)
  capability_inline  = merge([for key, capability in local.capabilities : { for name, policy in capability.inline : "${key}/${name}" => { key = key, name = name, json = policy } }]...)

  argocd_people = var.capabilities.argocd == null ? {} : {
    for role, people in { ADMIN = var.capabilities.argocd.admins, EDITOR = var.capabilities.argocd.editors, VIEWER = var.capabilities.argocd.viewers } : role => concat(
      [for id in sort(people.groups) : { id = id, type = "SSO_GROUP" }],
      [for id in sort(people.users) : { id = id, type = "SSO_USER" }],
    ) if length(people.groups) + length(people.users) > 0
  }

  event_names = {
    update_started       = "EKS Cluster Update Started"
    update_succeeded     = "EKS Cluster Update Succeeded"
    update_failed        = "EKS Cluster Update Failed"
    aws_update_started   = "EKS Managed Update Started"
    aws_update_succeeded = "EKS Managed Update Succeeded"
    aws_update_failed    = "EKS Managed Update Failed"
  }

  large_database  = tonumber(split(".", var.kubernetes_version)[1]) >= 34
  database_limits = { standard = 8, tier-xl = 16, tier-2xl = 16, tier-4xl = local.large_database ? 24 : 16, tier-8xl = local.large_database ? 24 : 16 }

  alarm_catalog = {
    api_errors       = { metric = "apiserver_request_total_5XX", statistic = "Sum", threshold = 1, periods = 5, points = 3, text = "The Kubernetes API of ${local.rendered_name} answers with errors. Look at the health of the cluster in EKS and at the logs api and audit, often a webhook is the reason." }
    api_throttled    = { metric = "apiserver_request_total_429", statistic = "Sum", threshold = 1, periods = 5, points = 3, text = "The Kubernetes API of ${local.rendered_name} refuses requests, because there are too many. Find the client in the log audit." }
    scheduler_errors = { metric = "scheduler_schedule_attempts_ERROR", statistic = "Sum", threshold = 1, periods = 5, points = 3, text = "Kubernetes cannot place pods in ${local.rendered_name} because of an internal error. Look at the log scheduler, and ask AWS if it stays." }
    waiting_pods     = { metric = "scheduler_pending_pods_UNSCHEDULABLE", statistic = "Sum", threshold = 1, periods = 5, points = 5, text = "Pods of ${local.rendered_name} find no room. Look at max_size of the node groups, at the autoscaler, and at labels and taints." }
    database_size    = { metric = "etcd_mvcc_db_total_size_in_use_in_bytes", statistic = "Maximum", threshold = local.database_limits[var.control_plane.tier] * 750000000, periods = 3, points = 3, text = "The database of ${local.rendered_name} is nearly full, and a full one takes no changes. Delete old objects, such as finished jobs and unused secrets." }
  }

  alarm_keys = keys(local.alarm_catalog)

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.text
      namespace           = "AWS/EKS"
      metric_name         = alarm.metric
      dimensions          = { ClusterName = aws_eks_cluster.this.name }
      statistic           = alarm.statistic
      period              = 60
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.points
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
