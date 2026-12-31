locals {
  failure_actions = {
    "aws:arc:start-zonal-autoshift" = {
      target      = "ManagedResources"
      type        = "aws:arc:zonal-shift-managed-resource"
      choose_by   = "any"
      required    = ["duration", "availabilityZoneIdentifier", "managedResourceTypes"]
      optional    = ["zonalAutoshiftStatus"]
      permissions = ["ShiftZones"]
    }

    "aws:cloudwatch:assert-alarm-state" = {
      target      = null
      type        = null
      choose_by   = "none"
      required    = ["alarmArns", "alarmStates"]
      optional    = []
      permissions = ["ReadAlarms"]
    }

    "aws:dynamodb:global-table-pause-replication" = {
      target      = "Tables"
      type        = "aws:dynamodb:global-table"
      choose_by   = "any"
      required    = ["duration"]
      optional    = []
      permissions = ["PauseTables", "InjectTableErrors"]
    }

    "aws:dsql:cluster-connection-failure" = {
      target      = "Clusters"
      type        = "aws:dsql:cluster"
      choose_by   = "any"
      required    = ["duration", "percentage"]
      optional    = []
      permissions = ["InjectDsqlErrors", "DescribeDsqlClusters"]
    }

    "aws:ebs:pause-volume-io" = {
      target      = "Volumes"
      type        = "aws:ec2:ebs-volume"
      choose_by   = "any"
      required    = ["duration"]
      optional    = []
      permissions = ["PauseVolumes", "DescribeVolumes"]
    }

    "aws:ebs:volume-io-latency" = {
      target      = "Volumes"
      type        = "aws:ec2:ebs-volume"
      choose_by   = "any"
      required    = ["duration"]
      optional    = ["readIOPercentage", "readIOLatencyMilliseconds", "writeIOPercentage", "writeIOLatencyMilliseconds"]
      permissions = ["SlowVolumes", "DescribeVolumes"]
    }

    "aws:ec2:api-insufficient-instance-capacity-error" = {
      target      = "Roles"
      type        = "aws:iam:role"
      choose_by   = "arn"
      required    = ["duration", "availabilityZoneIdentifiers", "percentage"]
      optional    = []
      permissions = ["RefuseApiCapacity"]
    }

    "aws:ec2:asg-insufficient-instance-capacity-error" = {
      target      = "AutoScalingGroups"
      type        = "aws:ec2:autoscaling-group"
      choose_by   = "any"
      required    = ["duration", "availabilityZoneIdentifiers"]
      optional    = ["percentage"]
      permissions = ["RefuseGroupCapacity", "DescribeScalingGroups"]
    }

    "aws:ec2:reboot-instances" = {
      target      = "Instances"
      type        = "aws:ec2:instance"
      choose_by   = "any"
      required    = []
      optional    = []
      permissions = ["RebootInstances", "DescribeInstances"]
    }

    "aws:ec2:send-spot-instance-interruptions" = {
      target      = "SpotInstances"
      type        = "aws:ec2:spot-instance"
      choose_by   = "any"
      required    = ["durationBeforeInterruption"]
      optional    = []
      permissions = ["InterruptSpotInstances", "DescribeInstances"]
    }

    "aws:ec2:stop-instances" = {
      target      = "Instances"
      type        = "aws:ec2:instance"
      choose_by   = "any"
      required    = []
      optional    = ["startInstancesAfterDuration", "completeIfInstancesTerminated", "skipOsShutdown"]
      permissions = ["StopInstances", "DescribeInstances", "GrantDiskKey"]
    }

    "aws:ec2:terminate-instances" = {
      target      = "Instances"
      type        = "aws:ec2:instance"
      choose_by   = "any"
      required    = []
      optional    = ["skipOsShutdown"]
      permissions = ["TerminateInstances", "DescribeInstances"]
    }

    "aws:ecs:drain-container-instances" = {
      target      = "Clusters"
      type        = "aws:ecs:cluster"
      choose_by   = "any"
      required    = ["drainagePercentage", "duration"]
      optional    = []
      permissions = ["DrainContainerInstances"]
    }

    "aws:ecs:stop-task" = {
      target      = "Tasks"
      type        = "aws:ecs:task"
      choose_by   = "task"
      required    = []
      optional    = []
      permissions = ["StopTasks", "DescribeTasks"]
    }

    "aws:ecs:task-cpu-stress" = {
      target      = "Tasks"
      type        = "aws:ecs:task"
      choose_by   = "task"
      required    = ["duration"]
      optional    = ["percent", "workers", "installDependencies"]
      permissions = ["DescribeTasks", "SendTaskFaults", "ControlCommands"]
    }

    "aws:ecs:task-io-stress" = {
      target      = "Tasks"
      type        = "aws:ecs:task"
      choose_by   = "task"
      required    = ["duration"]
      optional    = ["percent", "workers", "installDependencies"]
      permissions = ["DescribeTasks", "SendTaskFaults", "ControlCommands"]
    }

    "aws:ecs:task-kill-process" = {
      target      = "Tasks"
      type        = "aws:ecs:task"
      choose_by   = "task"
      required    = ["processName"]
      optional    = ["signal", "installDependencies"]
      permissions = ["DescribeTasks", "SendTaskFaults", "ControlCommands"]
    }

    "aws:ecs:task-network-blackhole-port" = {
      target      = "Tasks"
      type        = "aws:ecs:task"
      choose_by   = "task"
      required    = ["duration", "port", "trafficType"]
      optional    = ["protocol", "installDependencies", "useEcsFaultInjectionEndpoints"]
      permissions = ["DescribeTasks", "SendTaskFaults", "ControlCommands"]
    }

    "aws:ecs:task-network-latency" = {
      target      = "Tasks"
      type        = "aws:ecs:task"
      choose_by   = "task"
      required    = ["duration"]
      optional    = ["delayMilliseconds", "jitterMilliseconds", "flowsPercent", "sources", "installDependencies", "useEcsFaultInjectionEndpoints"]
      permissions = ["DescribeTasks", "SendTaskFaults", "ControlCommands", "DescribeContainerInstances", "DescribeInstances", "DescribeSubnets"]
    }

    "aws:ecs:task-network-packet-loss" = {
      target      = "Tasks"
      type        = "aws:ecs:task"
      choose_by   = "task"
      required    = ["duration"]
      optional    = ["lossPercent", "flowsPercent", "sources", "installDependencies", "useEcsFaultInjectionEndpoints"]
      permissions = ["DescribeTasks", "SendTaskFaults", "ControlCommands", "DescribeContainerInstances", "DescribeInstances", "DescribeSubnets"]
    }

    "aws:eks:inject-kubernetes-custom-resource" = {
      target      = "Cluster"
      type        = "aws:eks:cluster"
      choose_by   = "arn"
      required    = ["kubernetesApiVersion", "kubernetesKind", "kubernetesNamespace", "kubernetesSpec", "maxDuration"]
      optional    = []
      permissions = ["DescribeEksClusters"]
    }

    "aws:eks:pod-cpu-stress" = {
      target      = "Pods"
      type        = "aws:eks:pod"
      choose_by   = "pod"
      required    = ["duration", "kubernetesServiceAccount"]
      optional    = ["percent", "workers", "fisPodContainerImage", "maxErrorsPercent", "fisPodLabels", "fisPodAnnotations", "fisPodSecurityPolicy"]
      permissions = ["DescribeEksClusters", "DescribeSubnets"]
    }

    "aws:eks:pod-delete" = {
      target      = "Pods"
      type        = "aws:eks:pod"
      choose_by   = "pod"
      required    = ["kubernetesServiceAccount"]
      optional    = ["gracePeriodSeconds", "fisPodContainerImage", "maxErrorsPercent", "fisPodLabels", "fisPodAnnotations", "fisPodSecurityPolicy"]
      permissions = ["DescribeEksClusters", "DescribeSubnets"]
    }

    "aws:eks:pod-io-stress" = {
      target      = "Pods"
      type        = "aws:eks:pod"
      choose_by   = "pod"
      required    = ["duration", "kubernetesServiceAccount"]
      optional    = ["percent", "workers", "fisPodContainerImage", "maxErrorsPercent", "fisPodLabels", "fisPodAnnotations", "fisPodSecurityPolicy"]
      permissions = ["DescribeEksClusters", "DescribeSubnets"]
    }

    "aws:eks:pod-memory-stress" = {
      target      = "Pods"
      type        = "aws:eks:pod"
      choose_by   = "pod"
      required    = ["duration", "kubernetesServiceAccount"]
      optional    = ["percent", "workers", "fisPodContainerImage", "maxErrorsPercent", "fisPodLabels", "fisPodAnnotations", "fisPodSecurityPolicy"]
      permissions = ["DescribeEksClusters", "DescribeSubnets"]
    }

    "aws:eks:pod-network-blackhole-port" = {
      target      = "Pods"
      type        = "aws:eks:pod"
      choose_by   = "pod"
      required    = ["duration", "protocol", "trafficType", "port", "kubernetesServiceAccount"]
      optional    = ["fisPodContainerImage", "maxErrorsPercent", "fisPodLabels", "fisPodAnnotations"]
      permissions = ["DescribeEksClusters", "DescribeSubnets"]
    }

    "aws:eks:pod-network-latency" = {
      target      = "Pods"
      type        = "aws:eks:pod"
      choose_by   = "pod"
      required    = ["duration", "kubernetesServiceAccount"]
      optional    = ["interface", "delayMilliseconds", "jitterMilliseconds", "flowsPercent", "sources", "fisPodContainerImage", "maxErrorsPercent", "fisPodLabels", "fisPodAnnotations"]
      permissions = ["DescribeEksClusters", "DescribeSubnets"]
    }

    "aws:eks:pod-network-packet-loss" = {
      target      = "Pods"
      type        = "aws:eks:pod"
      choose_by   = "pod"
      required    = ["duration", "kubernetesServiceAccount"]
      optional    = ["interface", "lossPercent", "flowsPercent", "sources", "fisPodContainerImage", "maxErrorsPercent", "fisPodLabels", "fisPodAnnotations"]
      permissions = ["DescribeEksClusters", "DescribeSubnets"]
    }

    "aws:eks:terminate-nodegroup-instances" = {
      target      = "Nodegroups"
      type        = "aws:eks:nodegroup"
      choose_by   = "any"
      required    = ["instanceTerminationPercentage"]
      optional    = []
      permissions = ["TerminateNodes", "DescribeInstances"]
    }

    "aws:elasticache:replicationgroup-interrupt-az-power" = {
      target      = "ReplicationGroups"
      type        = "aws:elasticache:replicationgroup"
      choose_by   = "any"
      required    = ["duration"]
      optional    = []
      permissions = ["InterruptCaches", "DescribeCaches"]
    }

    "aws:fis:inject-api-internal-error" = {
      target      = "Roles"
      type        = "aws:iam:role"
      choose_by   = "arn"
      required    = ["duration", "service", "percentage", "operations"]
      optional    = []
      permissions = ["InjectInternalErrors"]
    }

    "aws:fis:inject-api-throttle-error" = {
      target      = "Roles"
      type        = "aws:iam:role"
      choose_by   = "arn"
      required    = ["duration", "service", "percentage", "operations"]
      optional    = []
      permissions = ["InjectThrottling"]
    }

    "aws:fis:inject-api-unavailable-error" = {
      target      = "Roles"
      type        = "aws:iam:role"
      choose_by   = "arn"
      required    = ["duration", "service", "percentage", "operations"]
      optional    = []
      permissions = ["InjectUnavailable"]
    }

    "aws:fis:wait" = {
      target      = null
      type        = null
      choose_by   = "none"
      required    = ["duration"]
      optional    = []
      permissions = []
    }

    "aws:kinesis:stream-expired-iterator-exception" = {
      target      = "KinesisStreams"
      type        = "aws:kinesis:stream"
      choose_by   = "any"
      required    = ["duration", "percentage"]
      optional    = []
      permissions = ["ExpireStreamIterators"]
    }

    "aws:kinesis:stream-provisioned-throughput-exception" = {
      target      = "KinesisStreams"
      type        = "aws:kinesis:stream"
      choose_by   = "any"
      required    = ["duration", "percentage"]
      optional    = []
      permissions = ["ThrottleStreams"]
    }

    "aws:lambda:invocation-add-delay" = {
      target      = "Functions"
      type        = "aws:lambda:function"
      choose_by   = "any"
      required    = ["duration"]
      optional    = ["invocationPercentage", "startupDelayMilliseconds"]
      permissions = ["ReadFunctions"]
    }

    "aws:lambda:invocation-error" = {
      target      = "Functions"
      type        = "aws:lambda:function"
      choose_by   = "any"
      required    = ["duration", "preventExecution"]
      optional    = ["invocationPercentage"]
      permissions = ["ReadFunctions"]
    }

    "aws:lambda:invocation-http-integration-response" = {
      target      = "Functions"
      type        = "aws:lambda:function"
      choose_by   = "any"
      required    = ["contentTypeHeader", "duration", "preventExecution", "statusCode"]
      optional    = ["invocationPercentage"]
      permissions = ["ReadFunctions"]
    }

    "aws:memorydb:multi-region-cluster-pause-replication" = {
      target      = "MultiRegionClusters"
      type        = "aws:memorydb:multi-region-cluster"
      choose_by   = "any"
      required    = ["duration"]
      optional    = ["region"]
      permissions = ["PauseMemoryClusters", "DescribeMemoryClusters"]
    }

    "aws:network:disrupt-connectivity" = {
      target      = "Subnets"
      type        = "aws:ec2:subnet"
      choose_by   = "any"
      required    = ["duration", "scope"]
      optional    = ["prefixListIdentifier"]
      permissions = ["CreateAcls", "TagAcls", "EditAcls", "CreateAclsInVpcs", "ReplaceAcls", "DescribeNetwork", "ReadPrefixLists"]
    }

    "aws:network:disrupt-vpc-endpoint" = {
      target      = "VPCEndpoints"
      type        = "aws:ec2:vpc-endpoint"
      choose_by   = "any"
      required    = ["duration"]
      optional    = []
      permissions = ["AllowOtherRegions", "BlockEndpoints", "UseEndpointGroups", "CreateGroups", "TagGroups", "EditGroups", "DescribeNetwork"]
    }

    "aws:network:route-table-disrupt-cross-region-connectivity" = {
      target      = "Subnets"
      type        = "aws:ec2:subnet"
      choose_by   = "any"
      required    = ["duration", "region"]
      optional    = []
      permissions = ["CreateRouteTables", "CreateRouteTablesInVpcs", "TagRouteTables", "EditRouteTables", "DeleteRouteTables", "ReplaceRouteTables", "DetachRouteTables", "DetachSubnets", "AttachEndpointRoutes", "CreateInterfaces", "CreateInterfacesInSubnets", "TagInterfaces", "DeleteInterfaces", "CreatePrefixLists", "TagPrefixLists", "EditPrefixLists", "ReadPrefixLists", "DescribeNetwork"]
    }

    "aws:network:transit-gateway-disrupt-cross-region-connectivity" = {
      target      = "TransitGateways"
      type        = "aws:ec2:transit-gateway"
      choose_by   = "any"
      required    = ["duration", "region"]
      optional    = []
      permissions = ["SwitchTransitRoutes", "DescribeNetwork"]
    }

    "aws:rds:failover-db-cluster" = {
      target      = "Clusters"
      type        = "aws:rds:cluster"
      choose_by   = "any"
      required    = []
      optional    = []
      permissions = ["FailoverClusters", "DescribeDatabases"]
    }

    "aws:rds:reboot-db-instances" = {
      target      = "DBInstances"
      type        = "aws:rds:db"
      choose_by   = "any"
      required    = []
      optional    = ["forceFailover"]
      permissions = ["RebootDatabases", "DescribeDatabases"]
    }

    "aws:s3:bucket-pause-replication" = {
      target      = "Buckets"
      type        = "aws:s3:bucket"
      choose_by   = "tag"
      required    = ["duration", "region"]
      optional    = ["destinationBuckets", "prefixes"]
      permissions = ["ListBuckets", "PauseBuckets", "EditReplication"]
    }

    "aws:ssm:send-command" = {
      target      = "Instances"
      type        = "aws:ec2:instance"
      choose_by   = "any"
      required    = ["documentArn", "duration"]
      optional    = ["documentVersion", "documentParameters"]
      permissions = ["SendCommands", "ControlCommands", "DescribeInstances", "DescribeSubnets"]
    }

    "aws:ssm:start-automation-execution" = {
      target      = null
      type        = null
      choose_by   = "none"
      required    = ["documentArn", "maxDuration"]
      optional    = ["documentVersion", "documentParameters"]
      permissions = ["ControlAutomations"]
    }
  }
}
