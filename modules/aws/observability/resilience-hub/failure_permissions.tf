locals {
  failure_permissions = {
    AttachEndpointRoutes = {
      actions   = ["ec2:ModifyVpcEndpoint"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:route-table/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:ResourceTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    # AWS sends no tag with this one, so a limit by tag would refuse it.
    AllowOtherRegions = {
      actions    = ["vpce:AllowMultiRegion"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:vpc-endpoint/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    BlockEndpoints = {
      actions    = ["ec2:ModifyVpcEndpoint"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:vpc-endpoint/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    ControlAutomations = {
      actions    = ["ssm:GetAutomationExecution", "ssm:StopAutomationExecution", "ssm:StartAutomationExecution"]
      resources  = ["arn:${local.partition}:ssm:${local.region}:ACCOUNT:automation-execution/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    ControlCommands = {
      actions    = ["ssm:ListCommands", "ssm:CancelCommand"]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    CreateAcls = {
      actions   = ["ec2:CreateNetworkAcl"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:network-acl/*"]
      conditions = [
        { test = "StringEquals", variable = "aws:RequestTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    CreateAclsInVpcs = {
      actions    = ["ec2:CreateNetworkAcl"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:vpc/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    CreateGroups = {
      actions = ["ec2:CreateSecurityGroup"]
      resources = [
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:vpc/*",
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:security-group/*",
      ]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    CreateInterfaces = {
      actions   = ["ec2:CreateNetworkInterface"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:network-interface/*"]
      conditions = [
        { test = "StringEquals", variable = "aws:RequestTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    CreateInterfacesInSubnets = {
      actions = ["ec2:CreateNetworkInterface"]
      resources = [
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:subnet/*",
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:security-group/*",
      ]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    CreatePrefixLists = {
      actions   = ["ec2:CreateManagedPrefixList"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:prefix-list/*"]
      conditions = [
        { test = "StringEquals", variable = "aws:RequestTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    CreateRouteTables = {
      actions   = ["ec2:CreateRouteTable"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:route-table/*"]
      conditions = [
        { test = "StringEquals", variable = "aws:RequestTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    CreateRouteTablesInVpcs = {
      actions    = ["ec2:CreateRouteTable"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:vpc/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DeleteInterfaces = {
      actions   = ["ec2:DeleteNetworkInterface"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:network-interface/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:ResourceTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    DeleteRouteTables = {
      actions = ["ec2:DeleteRouteTable"]
      resources = [
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:route-table/*",
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:vpc/*",
      ]
      conditions = [
        { test = "StringEquals", variable = "ec2:ResourceTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    DescribeCaches = {
      actions    = ["elasticache:DescribeReplicationGroups"]
      resources  = ["arn:${local.partition}:elasticache:${local.region}:ACCOUNT:replicationgroup:*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeContainerInstances = {
      actions    = ["ecs:DescribeContainerInstances"]
      resources  = ["arn:${local.partition}:ecs:${local.region}:ACCOUNT:container-instance/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeDatabases = {
      actions = ["rds:DescribeDBClusters", "rds:DescribeDBInstances"]
      resources = [
        "arn:${local.partition}:rds:${local.region}:ACCOUNT:cluster:*",
        "arn:${local.partition}:rds:${local.region}:ACCOUNT:db:*",
      ]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeDsqlClusters = {
      actions    = ["dsql:GetCluster"]
      resources  = ["arn:${local.partition}:dsql:${local.region}:ACCOUNT:cluster/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeEksClusters = {
      actions    = ["eks:DescribeCluster"]
      resources  = ["arn:${local.partition}:eks:${local.region}:ACCOUNT:cluster/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeInstances = {
      actions    = ["ec2:DescribeInstances"]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeMemoryClusters = {
      actions    = ["memorydb:DescribeMultiRegionClusters"]
      resources  = ["arn:${local.partition}:memorydb::ACCOUNT:multiregioncluster/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeNetwork = {
      actions = [
        "ec2:DescribeManagedPrefixLists",
        "ec2:DescribeNetworkAcls",
        "ec2:DescribeNetworkInterfaces",
        "ec2:DescribeRouteTables",
        "ec2:DescribeSecurityGroups",
        "ec2:DescribeSubnets",
        "ec2:DescribeTransitGatewayAttachments",
        "ec2:DescribeTransitGatewayPeeringAttachments",
        "ec2:DescribeTransitGateways",
        "ec2:DescribeVpcEndpoints",
        "ec2:DescribeVpcPeeringConnections",
        "ec2:DescribeVpcs",
      ]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeScalingGroups = {
      actions    = ["autoscaling:DescribeAutoScalingGroups"]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeSubnets = {
      actions    = ["ec2:DescribeSubnets"]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeTasks = {
      actions    = ["ecs:DescribeTasks", "ecs:ListTasks"]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DescribeVolumes = {
      actions    = ["ec2:DescribeVolumes"]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DetachRouteTables = {
      actions   = ["ec2:DisassociateRouteTable"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:route-table/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:ResourceTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    DetachSubnets = {
      actions    = ["ec2:DisassociateRouteTable"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:subnet/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    DrainContainerInstances = {
      actions = ["ecs:DescribeClusters", "ecs:ListContainerInstances", "ecs:UpdateContainerInstancesState"]
      resources = [
        "arn:${local.partition}:ecs:${local.region}:ACCOUNT:cluster/*",
        "arn:${local.partition}:ecs:${local.region}:ACCOUNT:container-instance/*",
      ]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    EditAcls = {
      actions = ["ec2:CreateNetworkAclEntry", "ec2:DeleteNetworkAcl"]
      resources = [
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:network-acl/*",
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:vpc/*",
      ]
      conditions = [
        { test = "StringEquals", variable = "ec2:ResourceTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    EditGroups = {
      actions   = ["ec2:DeleteSecurityGroup", "ec2:RevokeSecurityGroupEgress"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:security-group/*"]
      conditions = [
        { test = "StringEquals", variable = "aws:ResourceTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    EditPrefixLists = {
      actions   = ["ec2:DeleteManagedPrefixList", "ec2:ModifyManagedPrefixList"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:prefix-list/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:ResourceTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    EditReplication = {
      actions   = ["s3:GetReplicationConfiguration", "s3:PutReplicationConfiguration"]
      resources = ["arn:${local.partition}:s3:::*"]
      conditions = [
        { test = "BoolIfExists", variable = "s3:isReplicationPauseRequest", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    EditRouteTables = {
      actions   = ["ec2:CreateRoute"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:route-table/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:ResourceTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    ExpireStreamIterators = {
      actions   = ["kinesis:InjectApiError"]
      resources = ["*"]
      conditions = [
        { test = "ForAnyValue:StringEquals", variable = "kinesis:FisActionId", values = ["aws:kinesis:stream-expired-iterator-exception"] },
      ]
      limit    = "kinesis"
      suffixes = [""]
    }

    FailoverClusters = {
      actions    = ["rds:FailoverDBCluster"]
      resources  = ["arn:${local.partition}:rds:${local.region}:ACCOUNT:cluster:*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    GrantDiskKey = {
      actions   = ["kms:CreateGrant"]
      resources = ["arn:${local.partition}:kms:${local.region}:ACCOUNT:key/*"]
      conditions = [
        { test = "StringEquals", variable = "kms:ViaService", values = ["ec2.${local.region}.${data.aws_partition.current.dns_suffix}"] },
        { test = "Bool", variable = "kms:GrantIsForAWSResource", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    InjectDsqlErrors = {
      actions   = ["dsql:InjectError"]
      resources = ["*"]
      conditions = [
        { test = "ForAnyValue:StringEquals", variable = "dsql:FisActionId", values = ["aws:dsql:cluster-connection-failure"] },
      ]
      limit    = "dsql"
      suffixes = [""]
    }

    InjectInternalErrors = {
      actions    = ["fis:InjectApiInternalError"]
      resources  = ["arn:${local.partition}:fis:${local.region}:ACCOUNT:experiment/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    InjectTableErrors = {
      actions   = ["dynamodb:InjectError"]
      resources = ["*"]
      conditions = [
        { test = "ForAnyValue:StringEquals", variable = "dynamodb:FisActionId", values = ["aws:dynamodb:global-table-pause-replication"] },
      ]
      limit    = "dynamodb"
      suffixes = [""]
    }

    InjectThrottling = {
      actions    = ["fis:InjectApiThrottleError"]
      resources  = ["arn:${local.partition}:fis:${local.region}:ACCOUNT:experiment/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    InjectUnavailable = {
      actions    = ["fis:InjectApiUnavailableError"]
      resources  = ["arn:${local.partition}:fis:${local.region}:ACCOUNT:experiment/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    InterruptCaches = {
      actions    = ["elasticache:InterruptClusterAzPower"]
      resources  = ["arn:${local.partition}:elasticache:${local.region}:ACCOUNT:replicationgroup:*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    InterruptSpotInstances = {
      actions    = ["ec2:SendSpotInstanceInterruptions"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:instance/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    ListBuckets = {
      actions    = ["s3:ListAllMyBuckets"]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    PauseBuckets = {
      actions    = ["s3:PauseReplication"]
      resources  = ["arn:${local.partition}:s3:::*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    PauseMemoryClusters = {
      actions    = ["memorydb:PauseMultiRegionClusterReplication"]
      resources  = ["arn:${local.partition}:memorydb::ACCOUNT:multiregioncluster/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    PauseTables = {
      actions = [
        "dynamodb:DescribeTable",
        "dynamodb:PutResourcePolicy",
        "dynamodb:GetResourcePolicy",
        "dynamodb:DeleteResourcePolicy",
      ]
      resources  = ["arn:${local.partition}:dynamodb:${local.region}:ACCOUNT:table/*"]
      conditions = []
      limit      = "arn"
      suffixes   = ["", "/stream/*"]
    }

    PauseVolumes = {
      actions    = ["ec2:PauseVolumeIO"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:volume/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    ReadAlarms = {
      actions    = ["cloudwatch:DescribeAlarms"]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    ReadFunctions = {
      actions    = ["lambda:GetFunction"]
      resources  = ["arn:${local.partition}:lambda:${local.region}:ACCOUNT:function:*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    ReadPrefixLists = {
      actions    = ["ec2:GetManagedPrefixListEntries"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:prefix-list/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    RebootDatabases = {
      actions    = ["rds:RebootDBInstance"]
      resources  = ["arn:${local.partition}:rds:${local.region}:ACCOUNT:db:*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    RebootInstances = {
      actions    = ["ec2:RebootInstances"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:instance/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    RefuseApiCapacity = {
      actions   = ["ec2:InjectApiError"]
      resources = ["*"]
      conditions = [
        { test = "ForAnyValue:StringEquals", variable = "ec2:FisActionId", values = ["aws:ec2:api-insufficient-instance-capacity-error"] },
      ]
      limit    = "ec2"
      suffixes = [""]
    }

    RefuseGroupCapacity = {
      actions   = ["ec2:InjectApiError"]
      resources = ["*"]
      conditions = [
        { test = "ForAnyValue:StringEquals", variable = "ec2:FisActionId", values = ["aws:ec2:asg-insufficient-instance-capacity-error"] },
      ]
      limit    = "ec2"
      suffixes = [""]
    }

    ReplaceAcls = {
      actions = ["ec2:ReplaceNetworkAclAssociation"]
      resources = [
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:subnet/*",
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:network-acl/*",
      ]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    ReplaceRouteTables = {
      actions = ["ec2:ReplaceRouteTableAssociation", "ec2:AssociateRouteTable"]
      resources = [
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:subnet/*",
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:route-table/*",
      ]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    SendCommands = {
      actions    = ["ssm:SendCommand"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:instance/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    SendTaskFaults = {
      actions = ["ssm:SendCommand"]
      resources = [
        "arn:${local.partition}:ssm:${local.region}:ACCOUNT:managed-instance/*",
        "arn:${local.partition}:ssm:${local.region}::document/AWSFIS-Run-*",
      ]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    ShiftZones = {
      actions = [
        "arc-zonal-shift:StartZonalShift",
        "arc-zonal-shift:GetManagedResource",
        "arc-zonal-shift:UpdateZonalShift",
        "arc-zonal-shift:CancelZonalShift",
        "arc-zonal-shift:ListManagedResources",
        "autoscaling:DescribeTags",
      ]
      resources  = ["*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    SlowVolumes = {
      actions    = ["ec2:InjectVolumeIOLatency"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:volume/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    StopInstances = {
      actions    = ["ec2:StopInstances", "ec2:StartInstances"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:instance/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    StopTasks = {
      actions    = ["ecs:StopTask"]
      resources  = ["arn:${local.partition}:ecs:${local.region}:ACCOUNT:task/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    SwitchTransitRoutes = {
      actions = ["ec2:AssociateTransitGatewayRouteTable", "ec2:DisassociateTransitGatewayRouteTable"]
      resources = [
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:transit-gateway-route-table/*",
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:transit-gateway-attachment/*",
      ]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    TagAcls = {
      actions   = ["ec2:CreateTags"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:network-acl/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:CreateAction", values = ["CreateNetworkAcl"] },
        { test = "StringEquals", variable = "aws:RequestTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    TagGroups = {
      actions   = ["ec2:CreateTags"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:security-group/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:CreateAction", values = ["CreateSecurityGroup"] },
        { test = "StringEquals", variable = "aws:RequestTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    TagInterfaces = {
      actions   = ["ec2:CreateTags"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:network-interface/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:CreateAction", values = ["CreateNetworkInterface"] },
        { test = "StringEquals", variable = "aws:RequestTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    TagPrefixLists = {
      actions   = ["ec2:CreateTags"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:prefix-list/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:CreateAction", values = ["CreateManagedPrefixList"] },
        { test = "StringEquals", variable = "aws:RequestTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    TagRouteTables = {
      actions   = ["ec2:CreateTags"]
      resources = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:route-table/*"]
      conditions = [
        { test = "StringEquals", variable = "ec2:CreateAction", values = ["CreateRouteTable"] },
        { test = "StringEquals", variable = "aws:RequestTag/managedByFIS", values = ["true"] },
      ]
      limit    = "none"
      suffixes = [""]
    }

    TerminateInstances = {
      actions    = ["ec2:TerminateInstances"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:instance/*"]
      conditions = []
      limit      = "both"
      suffixes   = [""]
    }

    TerminateNodes = {
      actions = ["ec2:TerminateInstances", "eks:DescribeNodegroup"]
      resources = [
        "arn:${local.partition}:ec2:${local.region}:ACCOUNT:instance/*",
        "arn:${local.partition}:eks:${local.region}:ACCOUNT:nodegroup/*",
      ]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }

    ThrottleStreams = {
      actions   = ["kinesis:InjectApiError"]
      resources = ["*"]
      conditions = [
        { test = "ForAnyValue:StringEquals", variable = "kinesis:FisActionId", values = ["aws:kinesis:stream-provisioned-throughput-exception"] },
      ]
      limit    = "kinesis"
      suffixes = [""]
    }

    UseEndpointGroups = {
      actions    = ["ec2:ModifyVpcEndpoint"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:ACCOUNT:security-group/*"]
      conditions = []
      limit      = "none"
      suffixes   = [""]
    }
  }
}
