variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change replaces the queues, and waiting jobs are lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_-]*$", var.application))
    error_message = "application must start with a letter or digit and have only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change replaces the queues, and waiting jobs are lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 68
    error_message = "<application>-<environment>-<name> must be at most 68 characters, because labels are added. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags, also for the servers, disks and the tasks of the jobs. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "compute_environments" {
  description = "Where jobs run, by your own label. runs_on: fargate (no servers), ec2 (own servers) or eks (own servers in eks_cluster). subnet_ids: in two zones, or one_zone = true. max_vcpus: the limit for all jobs together, also of the cost. spot = true is cheaper, but AWS can stop a job at any time. enabled = false takes no new jobs. The rest is only for ec2 and eks: instance_types (types, families, default_arm64 or default_x86_64; left out it is default_arm64, ARM servers, so build the images for ARM), min_vcpus (always running, always paid), gpu (needs instance_types with GPUs), detailed_monitoring (numbers of each server every minute, which costs money), image_id, root_disk (size left out: 30 GiB on ec2 and 20 GiB on eks, the size of the image of AWS), user_data in the MIME multi-part format, placement_group, max_price_percent (of the normal price, for spot), public_ips allows subnets that give public addresses, and update says what happens to running jobs when the servers are replaced."
  type = map(object({
    runs_on             = optional(string, "fargate")
    subnet_ids          = list(string)
    security_group_ids  = list(string)
    max_vcpus           = optional(number, 16)
    spot                = optional(bool, false)
    enabled             = optional(bool, true)
    one_zone            = optional(bool, false)
    public_ips          = optional(bool, false)
    instance_types      = optional(set(string), ["default_arm64"])
    min_vcpus           = optional(number, 0)
    gpu                 = optional(bool, false)
    detailed_monitoring = optional(bool, false)
    image_id            = optional(string, null)
    user_data           = optional(string, null)
    placement_group     = optional(string, null)
    max_price_percent   = optional(number, null)
    root_disk = optional(object({
      device_name = optional(string, "/dev/xvda")
      size        = optional(number, null)
      iops        = optional(number, 3000)
      throughput  = optional(number, 125)
    }), {})
    update = optional(object({
      stop_jobs    = optional(bool, false)
      wait_minutes = optional(number, 30)
    }), {})
  }))
  nullable = false

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)))]) == 0
    error_message = "compute_environments labels start with a lowercase letter and have at most 31 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)))])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(contains(["fargate", "ec2", "eks"], item.runs_on))]) == 0
    error_message = "compute_environments runs_on must be fargate, ec2 or eks. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(contains(["fargate", "ec2", "eks"], item.runs_on))])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(item.runs_on != "eks" || var.eks_cluster != null)]) == 0
    error_message = "compute_environments with runs_on eks need eks_cluster. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(item.runs_on != "eks" || var.eks_cluster != null)])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(length(item.subnet_ids) >= 1 && length(item.subnet_ids) <= 16 && alltrue([for id in item.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]))]) == 0
    error_message = "compute_environments subnet_ids need 1 to 16 subnet IDs, subnet-... Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(length(item.subnet_ids) >= 1 && length(item.subnet_ids) <= 16 && alltrue([for id in item.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]))])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(length(item.security_group_ids) >= 1 && length(item.security_group_ids) <= 5 && alltrue([for id in item.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]))]) == 0
    error_message = "compute_environments security_group_ids need 1 to 5 security group IDs, sg-... Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(length(item.security_group_ids) >= 1 && length(item.security_group_ids) <= 5 && alltrue([for id in item.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]))])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(item.max_vcpus >= 1 && item.min_vcpus >= 0 && item.min_vcpus <= item.max_vcpus && floor(item.max_vcpus) == item.max_vcpus && floor(item.min_vcpus) == item.min_vcpus)]) == 0
    error_message = "compute_environments max_vcpus must be a whole number from 1, and min_vcpus one from 0 to max_vcpus. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(item.max_vcpus >= 1 && item.min_vcpus >= 0 && item.min_vcpus <= item.max_vcpus && floor(item.max_vcpus) == item.max_vcpus && floor(item.min_vcpus) == item.min_vcpus)])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(item.runs_on != "fargate" || (item.min_vcpus == 0 && !item.gpu && !item.detailed_monitoring && !item.public_ips && item.image_id == null && item.user_data == null && item.placement_group == null && item.max_price_percent == null && item.instance_types == toset(["default_arm64"])))]) == 0
    error_message = "compute_environments on fargate have no servers: leave out instance_types, min_vcpus, gpu, detailed_monitoring, public_ips, image_id, user_data, placement_group and max_price_percent. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(item.runs_on != "fargate" || (item.min_vcpus == 0 && !item.gpu && !item.detailed_monitoring && !item.public_ips && item.image_id == null && item.user_data == null && item.placement_group == null && item.max_price_percent == null && item.instance_types == toset(["default_arm64"])))])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(length(item.instance_types) > 0 && alltrue([for type in item.instance_types : can(regex("^(default_x86_64|default_arm64|[a-z][a-z0-9-]*[0-9][a-z0-9-]*([.][a-z0-9-]+)?)$", type))]))]) == 0
    error_message = "compute_environments instance_types must be types such as m7i.large, families such as m7i, default_x86_64 or default_arm64. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(length(item.instance_types) > 0 && alltrue([for type in item.instance_types : can(regex("^(default_x86_64|default_arm64|[a-z][a-z0-9-]*[0-9][a-z0-9-]*([.][a-z0-9-]+)?)$", type))]))])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(length(distinct([for type in item.instance_types : can(regex(local.arm_types, type))])) <= 1)]) == 0
    error_message = "compute_environments instance_types cannot mix x86 and ARM. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(length(distinct([for type in item.instance_types : can(regex(local.arm_types, type))])) <= 1)])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(!item.gpu || item.image_id != null || !anytrue([for type in item.instance_types : can(regex(local.arm_types, type))]))]) == 0
    error_message = "compute_environments with gpu = true need instance_types with x86 GPUs, such as g6 or p5: the default is ARM without GPUs, and the GPU image of AWS does not run on Graviton. Only an image_id of your own may use ARM. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(!item.gpu || item.image_id != null || !anytrue([for type in item.instance_types : can(regex(local.arm_types, type))]))])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(item.image_id == null ? true : can(regex("^ami-[0-9a-f]{8,17}$", item.image_id)))]) == 0
    error_message = "compute_environments image_id must be an AMI ID, ami-... Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(item.image_id == null ? true : can(regex("^ami-[0-9a-f]{8,17}$", item.image_id)))])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(item.user_data == null ? true : strcontains(item.user_data, "multipart/mixed") && length(item.user_data) <= 16384)]) == 0
    error_message = "compute_environments user_data must be MIME multi-part (Content-Type: multipart/mixed) with at most 16384 characters. Batch adds its own part. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(item.user_data == null ? true : strcontains(item.user_data, "multipart/mixed") && length(item.user_data) <= 16384)])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(item.max_price_percent == null ? true : item.spot && item.max_price_percent >= 1 && item.max_price_percent <= 100 && floor(item.max_price_percent) == item.max_price_percent)]) == 0
    error_message = "compute_environments max_price_percent needs spot = true and a whole number from 1 to 100. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(item.max_price_percent == null ? true : item.spot && item.max_price_percent >= 1 && item.max_price_percent <= 100 && floor(item.max_price_percent) == item.max_price_percent)])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(can(regex("^/dev/[a-z0-9/]+$", item.root_disk.device_name)) && coalesce(item.root_disk.size, item.runs_on == "eks" ? 20 : 30) >= (item.runs_on == "eks" ? 20 : 30) && coalesce(item.root_disk.size, 30) <= 65536 && item.root_disk.iops >= 3000 && item.root_disk.iops <= 80000 && item.root_disk.throughput >= 125 && item.root_disk.throughput <= 2000)]) == 0
    error_message = "compute_environments root_disk takes device_name /dev/..., size from 30 (from 20 with runs_on eks) to 65536, iops 3000 to 80000 and throughput 125 to 2000. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(can(regex("^/dev/[a-z0-9/]+$", item.root_disk.device_name)) && coalesce(item.root_disk.size, item.runs_on == "eks" ? 20 : 30) >= (item.runs_on == "eks" ? 20 : 30) && coalesce(item.root_disk.size, 30) <= 65536 && item.root_disk.iops >= 3000 && item.root_disk.iops <= 80000 && item.root_disk.throughput >= 125 && item.root_disk.throughput <= 2000)])}."
  }

  validation {
    condition     = length([for label, item in var.compute_environments : label if !(item.update.wait_minutes >= 1 && item.update.wait_minutes <= 360 && floor(item.update.wait_minutes) == item.update.wait_minutes)]) == 0
    error_message = "compute_environments update.wait_minutes must be a whole number from 1 to 360. Invalid: ${join(", ", [for label, item in var.compute_environments : label if !(item.update.wait_minutes >= 1 && item.update.wait_minutes <= 360 && floor(item.update.wait_minutes) == item.update.wait_minutes)])}."
  }
}

variable "eks_cluster" {
  description = "Existing EKS cluster for environments with runs_on eks. arn and node_role_arn come from compute/eks. namespace is a Kubernetes namespace that exists already and is only for Batch. manage_access = false when somebody else gives Batch its rights in the namespace."
  type = object({
    arn           = string
    namespace     = string
    node_role_arn = string
    manage_access = optional(bool, true)
  })
  default = null

  validation {
    condition     = var.eks_cluster == null ? true : can(regex("^arn:aws[a-z-]*:eks:[a-z0-9-]+:[0-9]{12}:cluster/[A-Za-z0-9_-]+$", var.eks_cluster.arn))
    error_message = "eks_cluster.arn must be the ARN of an EKS cluster. Got \"${try(coalesce(var.eks_cluster.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.eks_cluster == null ? true : can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", var.eks_cluster.namespace)) && !contains(["default", "kube-system", "kube-public", "kube-node-lease"], var.eks_cluster.namespace)
    error_message = "eks_cluster.namespace must be a Kubernetes name with at most 63 characters, and not default or a kube- namespace. Got \"${try(coalesce(var.eks_cluster.namespace, "null"), "null")}\"."
  }

  validation {
    condition     = var.eks_cluster == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.eks_cluster.node_role_arn))
    error_message = "eks_cluster.node_role_arn must be the ARN of an IAM role. Got \"${try(coalesce(var.eks_cluster.node_role_arn, "null"), "null")}\"."
  }
}

variable "scheduling_policies" {
  description = "Fair sharing between teams or apps, by your own label. weights: share identifier to weight from 0.0001 to 999.9999, where a LOWER weight gets more. A name may end in *. decay_seconds: how long past use counts. reserve_percent keeps room for shares that are not active yet."
  type = map(object({
    weights         = optional(map(number), {})
    decay_seconds   = optional(number, 3600)
    reserve_percent = optional(number, 0)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.scheduling_policies : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)))]) == 0
    error_message = "scheduling_policies labels start with a lowercase letter and have at most 31 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.scheduling_policies : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)))])}."
  }

  validation {
    condition     = length([for label, item in var.scheduling_policies : label if !(length(item.weights) <= 500 && alltrue([for share, weight in item.weights : can(regex("^[0-9A-Za-z]{1,254}[*]?$", share)) && weight >= 0.0001 && weight <= 999.9999]))]) == 0
    error_message = "scheduling_policies weights take letters and digits, with * only at the end, and weights from 0.0001 to 999.9999. Invalid: ${join(", ", [for label, item in var.scheduling_policies : label if !(length(item.weights) <= 500 && alltrue([for share, weight in item.weights : can(regex("^[0-9A-Za-z]{1,254}[*]?$", share)) && weight >= 0.0001 && weight <= 999.9999]))])}."
  }

  validation {
    condition     = length([for label, item in var.scheduling_policies : label if !(item.decay_seconds >= 600 && item.decay_seconds <= 604800 && item.reserve_percent >= 0 && item.reserve_percent <= 99)]) == 0
    error_message = "scheduling_policies take decay_seconds from 600 to 604800 and reserve_percent from 0 to 99. Invalid: ${join(", ", [for label, item in var.scheduling_policies : label if !(item.decay_seconds >= 600 && item.decay_seconds <= 604800 && item.reserve_percent >= 0 && item.reserve_percent <= 99)])}."
  }
}

variable "job_queues" {
  description = "Queues by your own label. compute_environments: 1 to 3 labels, the first is tried first. A higher priority goes first when queues share an environment. scheduling_policy: label for fair sharing, which you can only choose when you create the queue. cancel_stuck_after: seconds until the job at the front is cancelled, for no_capacity, too_big (more than max_vcpus) and wrong_requirements (no server fits). enabled = false takes no new jobs."
  type = map(object({
    compute_environments = list(string)
    priority             = optional(number, 1)
    scheduling_policy    = optional(string, null)
    cancel_stuck_after   = optional(map(number), {})
    enabled              = optional(bool, true)
  }))
  nullable = false

  validation {
    condition     = length([for label, item in var.job_queues : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)))]) == 0
    error_message = "job_queues labels start with a lowercase letter and have at most 31 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.job_queues : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)))])}."
  }

  validation {
    condition     = length([for label, item in var.job_queues : label if !(length(item.compute_environments) >= 1 && length(item.compute_environments) <= 3 && length(distinct(item.compute_environments)) == length(item.compute_environments) && length(setsubtract(item.compute_environments, keys(var.compute_environments))) == 0)]) == 0
    error_message = "job_queues compute_environments need 1 to 3 different labels of compute_environments. Invalid: ${join(", ", [for label, item in var.job_queues : label if !(length(item.compute_environments) >= 1 && length(item.compute_environments) <= 3 && length(distinct(item.compute_environments)) == length(item.compute_environments) && length(setsubtract(item.compute_environments, keys(var.compute_environments))) == 0)])}."
  }

  validation {
    condition     = length([for label, item in var.job_queues : label if !(length(distinct([for key in item.compute_environments : try(var.compute_environments[key].runs_on, "unknown")])) <= 1)]) == 0
    error_message = "job_queues cannot mix fargate, ec2 and eks. Invalid: ${join(", ", [for label, item in var.job_queues : label if !(length(distinct([for key in item.compute_environments : try(var.compute_environments[key].runs_on, "unknown")])) <= 1)])}."
  }

  validation {
    condition     = length([for label, item in var.job_queues : label if !(length(distinct([for key in item.compute_environments : local.server_processors[key] if contains(keys(local.server_processors), key)])) <= 1)]) == 0
    error_message = "job_queues cannot mix x86 and ARM servers. instance_types left out is default_arm64: give all environments of the queue the same processor. Invalid: ${join(", ", [for label, item in var.job_queues : label if !(length(distinct([for key in item.compute_environments : local.server_processors[key] if contains(keys(local.server_processors), key)])) <= 1)])}."
  }

  validation {
    condition     = length([for label, item in var.job_queues : label if !(item.priority >= 0 && item.priority <= 1000 && floor(item.priority) == item.priority)]) == 0
    error_message = "job_queues priority must be a whole number from 0 to 1000. Invalid: ${join(", ", [for label, item in var.job_queues : label if !(item.priority >= 0 && item.priority <= 1000 && floor(item.priority) == item.priority)])}."
  }

  validation {
    condition     = length([for label, item in var.job_queues : label if !(item.scheduling_policy == null ? true : contains(keys(var.scheduling_policies), item.scheduling_policy))]) == 0
    error_message = "job_queues scheduling_policy must be a label of scheduling_policies. Invalid: ${join(", ", [for label, item in var.job_queues : label if !(item.scheduling_policy == null ? true : contains(keys(var.scheduling_policies), item.scheduling_policy))])}."
  }

  validation {
    condition     = length([for label, item in var.job_queues : label if !(alltrue([for reason, seconds in item.cancel_stuck_after : contains(["no_capacity", "too_big", "wrong_requirements"], reason) && seconds >= 600 && seconds <= 86400 && floor(seconds) == seconds]))]) == 0
    error_message = "job_queues cancel_stuck_after takes no_capacity, too_big and wrong_requirements, each with 600 to 86400 seconds. Invalid: ${join(", ", [for label, item in var.job_queues : label if !(alltrue([for reason, seconds in item.cancel_stuck_after : contains(["no_capacity", "too_big", "wrong_requirements"], reason) && seconds >= 600 && seconds <= 86400 && floor(seconds) == seconds]))])}."
  }
}

variable "job_definitions" {
  description = "What runs, by your own label. runs_on must match the environment. vcpus and memory_mib: left out they are the smallest size, 0.25 vCPU (1 on ec2, which takes whole ones) and 512 MiB; for fargate only the pairs of the README. architecture: arm64 or x86_64, and the image must be built for it. Left out, a fargate job runs on arm64, and a job on ec2 or eks follows the instance_types of its environment. environment: no secrets. secrets: variable to the ARN of a secret or an SSM parameter. volumes: empty space by default, in memory with in_memory (only eks), or efs. run_as_non_root: Kubernetes refuses to start the container as root (only eks). sidecars: more containers of the same job. nodes above 1 runs one job on several servers at once, only on ec2. timeout_seconds = 0 is no limit. retry_rules: up to 5, the first match counts. role, managed_policy_arns and inline_policies are the rights of your code. For eks, service_account gives the rights. See the README for each field."
  type = map(object({
    image                    = string
    runs_on                  = optional(string, "fargate")
    command                  = optional(list(string), [])
    vcpus                    = optional(number, null)
    memory_mib               = optional(number, null)
    gpus                     = optional(number, 0)
    architecture             = optional(string, null)
    user                     = optional(string, null)
    run_as_non_root          = optional(bool, false)
    readonly_root_filesystem = optional(bool, true)
    environment              = optional(map(string), {})
    secrets                  = optional(map(string), {})
    parameters               = optional(map(string), {})
    volumes = optional(map(object({
      path      = string
      read_only = optional(bool, false)
      size_gib  = optional(number, 10)
      in_memory = optional(bool, false)
      efs = optional(object({
        file_system_arn  = string
        access_point_arn = string
      }), null)
    })), {})
    sidecars = optional(map(object({
      image                    = string
      command                  = optional(list(string), [])
      vcpus                    = number
      memory_mib               = number
      essential                = optional(bool, false)
      user                     = optional(string, null)
      readonly_root_filesystem = optional(bool, true)
      environment              = optional(map(string), {})
      secrets                  = optional(map(string), {})
    })), {})
    nodes                 = optional(number, 1)
    ephemeral_storage_gib = optional(number, null)
    public_ip             = optional(bool, false)
    execute_command       = optional(bool, false)
    service_account       = optional(string, null)
    timeout_seconds       = optional(number, 3600)
    attempts              = optional(number, 1)
    retry_rules = optional(list(object({
      action        = string
      exit_code     = optional(string, null)
      reason        = optional(string, null)
      status_reason = optional(string, null)
    })), [])
    scheduling_priority = optional(number, null)
    keep_old_revisions  = optional(bool, false)
    role                = optional(object({ arn = string }), null)
    managed_policy_arns = optional(list(string), [])
    inline_policies     = optional(map(string), {})
  }))
  nullable = false

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)))]) == 0
    error_message = "job_definitions labels start with a lowercase letter and have at most 31 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(contains(["fargate", "ec2", "eks"], item.runs_on) && contains(["x86_64", "arm64"], coalesce(item.architecture, "arm64")))]) == 0
    error_message = "job_definitions runs_on must be fargate, ec2 or eks, and architecture x86_64 or arm64. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(contains(["fargate", "ec2", "eks"], item.runs_on) && contains(["x86_64", "arm64"], coalesce(item.architecture, "arm64")))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.runs_on == "fargate" || item.architecture == null || length([for environment in values(var.compute_environments) : environment if environment.runs_on == item.runs_on]) == 0 ? true : contains([for key, processor in local.server_processors : processor if var.compute_environments[key].runs_on == item.runs_on], item.architecture))]) == 0
    error_message = "job_definitions architecture must be the processor of an environment with the same runs_on, and instance_types left out is default_arm64. Set instance_types of the environment, such as default_x86_64, or leave architecture out. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.runs_on == "fargate" || item.architecture == null || length([for environment in values(var.compute_environments) : environment if environment.runs_on == item.runs_on]) == 0 ? true : contains([for key, processor in local.server_processors : processor if var.compute_environments[key].runs_on == item.runs_on], item.architecture))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(alltrue([for image in concat([item.image], [for sidecar in values(item.sidecars) : sidecar.image]) : length(image) >= 1 && length(image) <= 255 && !can(regex("[ ]", image))]))]) == 0
    error_message = "job_definitions image must be the address of an image with at most 255 characters and no spaces. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(alltrue([for image in concat([item.image], [for sidecar in values(item.sidecars) : sidecar.image]) : length(image) >= 1 && length(image) <= 255 && !can(regex("[ ]", image))]))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.runs_on != "fargate" || contains(lookup(local.fargate_sizes, tostring(sum(concat([coalesce(item.vcpus, 0.25)], [for sidecar in values(item.sidecars) : sidecar.vcpus]))), []), sum(concat([coalesce(item.memory_mib, 512)], [for sidecar in values(item.sidecars) : sidecar.memory_mib]))))]) == 0
    error_message = "job_definitions on fargate need a pair of vcpus and memory_mib that Fargate offers, together with all sidecars. Left out they are 0.25 and 512, and 0.25 vCPU takes at most 2048: for more memory set vcpus too. See the README. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.runs_on != "fargate" || contains(lookup(local.fargate_sizes, tostring(sum(concat([coalesce(item.vcpus, 0.25)], [for sidecar in values(item.sidecars) : sidecar.vcpus]))), []), sum(concat([coalesce(item.memory_mib, 512)], [for sidecar in values(item.sidecars) : sidecar.memory_mib]))))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.runs_on == "fargate" || (coalesce(item.vcpus, 1) > 0 && coalesce(item.memory_mib, 512) >= 4 && (item.runs_on == "eks" ? floor(coalesce(item.vcpus, 0.25) * 4) == coalesce(item.vcpus, 0.25) * 4 : floor(coalesce(item.vcpus, 1)) == coalesce(item.vcpus, 1) && alltrue([for sidecar in values(item.sidecars) : sidecar.vcpus >= 1 && floor(sidecar.vcpus) == sidecar.vcpus && sidecar.memory_mib >= 4]))))]) == 0
    error_message = "job_definitions need whole vcpus on ec2, steps of 0.25 on eks, and at least 4 MiB of memory. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.runs_on == "fargate" || (coalesce(item.vcpus, 1) > 0 && coalesce(item.memory_mib, 512) >= 4 && (item.runs_on == "eks" ? floor(coalesce(item.vcpus, 0.25) * 4) == coalesce(item.vcpus, 0.25) * 4 : floor(coalesce(item.vcpus, 1)) == coalesce(item.vcpus, 1) && alltrue([for sidecar in values(item.sidecars) : sidecar.vcpus >= 1 && floor(sidecar.vcpus) == sidecar.vcpus && sidecar.memory_mib >= 4]))))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.gpus >= 0 && floor(item.gpus) == item.gpus && (item.gpus == 0 || item.runs_on != "fargate"))]) == 0
    error_message = "job_definitions gpus must be a whole number, and Fargate has no GPUs. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.gpus >= 0 && floor(item.gpus) == item.gpus && (item.gpus == 0 || item.runs_on != "fargate"))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(alltrue([for name in concat(keys(item.environment), keys(item.secrets), flatten([for sidecar in values(item.sidecars) : concat(keys(sidecar.environment), keys(sidecar.secrets))])) : can(regex("^[A-Za-z_][A-Za-z0-9_]*$", name)) && !startswith(name, "AWS_BATCH")]) && length(setintersection(keys(item.environment), keys(item.secrets))) == 0)]) == 0
    error_message = "job_definitions names in environment and secrets take letters, digits and _, must not start with AWS_BATCH, and must not be in both. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(alltrue([for name in concat(keys(item.environment), keys(item.secrets), flatten([for sidecar in values(item.sidecars) : concat(keys(sidecar.environment), keys(sidecar.secrets))])) : can(regex("^[A-Za-z_][A-Za-z0-9_]*$", name)) && !startswith(name, "AWS_BATCH")]) && length(setintersection(keys(item.environment), keys(item.secrets))) == 0)])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(alltrue([for arn in concat(values(item.secrets), flatten([for sidecar in values(item.sidecars) : values(sidecar.secrets)])) : can(regex("^arn:aws[a-z-]*:(secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:|ssm:[a-z0-9-]+:[0-9]{12}:parameter/).+$", arn))]))]) == 0
    error_message = "job_definitions secrets must be ARNs of Secrets Manager secrets or SSM parameters, never the value. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(alltrue([for arn in concat(values(item.secrets), flatten([for sidecar in values(item.sidecars) : values(sidecar.secrets)])) : can(regex("^arn:aws[a-z-]*:(secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:|ssm:[a-z0-9-]+:[0-9]{12}:parameter/).+$", arn))]))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(alltrue([for name, volume in item.volumes : can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", name)) && startswith(volume.path, "/") && volume.size_gib >= 1]))]) == 0
    error_message = "job_definitions volumes need names with lowercase letters, digits and -, a path that starts with /, and size_gib from 1. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(alltrue([for name, volume in item.volumes : can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", name)) && startswith(volume.path, "/") && volume.size_gib >= 1]))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(length([for volume in values(item.volumes) : volume if volume.in_memory]) == 0 || (item.runs_on == "eks" && sum([for volume in values(item.volumes) : volume.in_memory ? volume.size_gib : 0]) * 1024 <= coalesce(item.memory_mib, 512)))]) == 0
    error_message = "job_definitions volumes with in_memory are only for eks, and their size_gib together must fit into memory_mib (512 when left out), because it counts as memory of the container. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(length([for volume in values(item.volumes) : volume if volume.in_memory]) == 0 || (item.runs_on == "eks" && sum([for volume in values(item.volumes) : volume.in_memory ? volume.size_gib : 0]) * 1024 <= coalesce(item.memory_mib, 512)))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(alltrue([for volume in values(item.volumes) : volume.efs == null ? true : item.runs_on != "eks" && can(regex("^arn:aws[a-z-]*:elasticfilesystem:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]+$", volume.efs.file_system_arn)) && can(regex("^arn:aws[a-z-]*:elasticfilesystem:[a-z0-9-]+:[0-9]{12}:access-point/fsap-[0-9a-f]+$", volume.efs.access_point_arn))]))]) == 0
    error_message = "job_definitions volumes efs needs the ARNs of a file system and an access point, and is not for eks. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(alltrue([for volume in values(item.volumes) : volume.efs == null ? true : item.runs_on != "eks" && can(regex("^arn:aws[a-z-]*:elasticfilesystem:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]+$", volume.efs.file_system_arn)) && can(regex("^arn:aws[a-z-]*:elasticfilesystem:[a-z0-9-]+:[0-9]{12}:access-point/fsap-[0-9a-f]+$", volume.efs.access_point_arn))]))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(length(item.sidecars) == 0 || (item.runs_on != "eks" && item.nodes == 1 && alltrue([for name in keys(item.sidecars) : can(regex("^[a-z][a-z0-9-]{0,30}$", name)) && name != "main"])))]) == 0
    error_message = "job_definitions sidecars need fargate or ec2, one node, and names with lowercase letters, digits and - other than main. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(length(item.sidecars) == 0 || (item.runs_on != "eks" && item.nodes == 1 && alltrue([for name in keys(item.sidecars) : can(regex("^[a-z][a-z0-9-]{0,30}$", name)) && name != "main"])))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.nodes >= 1 && item.nodes <= 1000 && floor(item.nodes) == item.nodes && (item.nodes == 1 || item.runs_on == "ec2"))]) == 0
    error_message = "job_definitions nodes must be a whole number from 1 to 1000, and more than 1 only with runs_on ec2. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.nodes >= 1 && item.nodes <= 1000 && floor(item.nodes) == item.nodes && (item.nodes == 1 || item.runs_on == "ec2"))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.runs_on == "fargate" ? (item.ephemeral_storage_gib == null ? true : item.ephemeral_storage_gib >= 21 && item.ephemeral_storage_gib <= 200 && floor(item.ephemeral_storage_gib) == item.ephemeral_storage_gib) : item.ephemeral_storage_gib == null && !item.public_ip)]) == 0
    error_message = "job_definitions ephemeral_storage_gib (21 to 200) and public_ip are only for fargate. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.runs_on == "fargate" ? (item.ephemeral_storage_gib == null ? true : item.ephemeral_storage_gib >= 21 && item.ephemeral_storage_gib <= 200 && floor(item.ephemeral_storage_gib) == item.ephemeral_storage_gib) : item.ephemeral_storage_gib == null && !item.public_ip)])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(!item.execute_command || (item.runs_on != "eks" && item.nodes == 1 && !item.readonly_root_filesystem))]) == 0
    error_message = "job_definitions execute_command needs readonly_root_filesystem = false, one node, and fargate or ec2. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(!item.execute_command || (item.runs_on != "eks" && item.nodes == 1 && !item.readonly_root_filesystem))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.runs_on == "eks" ? length(item.secrets) == 0 && item.role == null && length(item.managed_policy_arns) == 0 && length(item.inline_policies) == 0 && (item.user == null ? true : can(regex("^[0-9]+(:[0-9]+)?$", item.user))) : item.service_account == null && !item.run_as_non_root)]) == 0
    error_message = "job_definitions on eks take their rights and secrets from service_account, and user must be a number, or user:group with two numbers. service_account and run_as_non_root are only for eks. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.runs_on == "eks" ? length(item.secrets) == 0 && item.role == null && length(item.managed_policy_arns) == 0 && length(item.inline_policies) == 0 && (item.user == null ? true : can(regex("^[0-9]+(:[0-9]+)?$", item.user))) : item.service_account == null && !item.run_as_non_root)])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.timeout_seconds == 0 || (item.timeout_seconds >= 60 && floor(item.timeout_seconds) == item.timeout_seconds))]) == 0
    error_message = "job_definitions timeout_seconds must be 0 for no limit, or a whole number from 60. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.timeout_seconds == 0 || (item.timeout_seconds >= 60 && floor(item.timeout_seconds) == item.timeout_seconds))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.attempts >= 1 && item.attempts <= 10 && floor(item.attempts) == item.attempts && length(item.retry_rules) <= 5 && alltrue([for rule in item.retry_rules : contains(["retry", "exit"], rule.action) && length(compact([rule.exit_code, rule.reason, rule.status_reason])) > 0]))]) == 0
    error_message = "job_definitions attempts must be 1 to 10, with at most 5 retry_rules. Each has the action retry or exit, and exit_code, reason or status_reason. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.attempts >= 1 && item.attempts <= 10 && floor(item.attempts) == item.attempts && length(item.retry_rules) <= 5 && alltrue([for rule in item.retry_rules : contains(["retry", "exit"], rule.action) && length(compact([rule.exit_code, rule.reason, rule.status_reason])) > 0]))])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.scheduling_priority == null ? true : item.scheduling_priority >= 0 && item.scheduling_priority <= 9999 && floor(item.scheduling_priority) == item.scheduling_priority)]) == 0
    error_message = "job_definitions scheduling_priority must be a whole number from 0 to 9999. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.scheduling_priority == null ? true : item.scheduling_priority >= 0 && item.scheduling_priority <= 9999 && floor(item.scheduling_priority) == item.scheduling_priority)])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(item.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) == 0 && length(item.inline_policies) == 0 && !item.execute_command && length([for volume in values(item.volumes) : volume if volume.efs != null]) == 0)]) == 0
    error_message = "job_definitions role.arn must be the ARN of an IAM role. With an own role the module adds no rights: leave out managed_policy_arns, inline_policies, execute_command and efs. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(item.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) == 0 && length(item.inline_policies) == 0 && !item.execute_command && length([for volume in values(item.volumes) : volume if volume.efs != null]) == 0)])}."
  }

  validation {
    condition     = length([for label, item in var.job_definitions : label if !(alltrue([for arn in item.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && !contains(keys(item.inline_policies), "job"))]) == 0
    error_message = "job_definitions managed_policy_arns must be ARNs of IAM policies, and inline_policies must not use the name job. Invalid: ${join(", ", [for label, item in var.job_definitions : label if !(alltrue([for arn in item.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && !contains(keys(item.inline_policies), "job"))])}."
  }
}

variable "schedules" {
  description = "Starts jobs at a time, by your own label. expression: rate(1 hour), cron(0 2 * * ? *) or at(2027-01-31T08:00:00), in timezone. job_queue and job_definition are labels of this module. command and environment change what the job gets, parameters fill Ref:: in the command. array_size starts so many copies. share_identifier is required for a queue with fair sharing. retry is for starting the job, not for the job itself."
  type = map(object({
    expression       = string
    timezone         = optional(string, "UTC")
    job_queue        = string
    job_definition   = string
    command          = optional(list(string), [])
    environment      = optional(map(string), {})
    parameters       = optional(map(string), {})
    array_size       = optional(number, null)
    share_identifier = optional(string, null)
    enabled          = optional(bool, true)
    retry = optional(object({
      max_age_seconds = optional(number, 3600)
      max_attempts    = optional(number, 10)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.schedules : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))]) == 0
    error_message = "schedules labels start with a lowercase letter and have at most 18 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.schedules : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))])}."
  }

  validation {
    condition     = length([for label, item in var.schedules : label if !(can(regex("^(rate|cron|at)[(].+[)]$", item.expression)) && can(regex("^[A-Za-z0-9_+/-]{1,50}$", item.timezone)))]) == 0
    error_message = "schedules expression must be rate(...), cron(...) or at(...), and timezone a name such as Europe/Berlin. Invalid: ${join(", ", [for label, item in var.schedules : label if !(can(regex("^(rate|cron|at)[(].+[)]$", item.expression)) && can(regex("^[A-Za-z0-9_+/-]{1,50}$", item.timezone)))])}."
  }

  validation {
    condition     = length([for label, item in var.schedules : label if !(try(var.job_definitions[item.job_definition].runs_on == var.compute_environments[var.job_queues[item.job_queue].compute_environments[0]].runs_on, false))]) == 0
    error_message = "schedules job_queue and job_definition must be labels of this module with the same runs_on. Invalid: ${join(", ", [for label, item in var.schedules : label if !(try(var.job_definitions[item.job_definition].runs_on == var.compute_environments[var.job_queues[item.job_queue].compute_environments[0]].runs_on, false))])}."
  }

  validation {
    condition     = length([for label, item in var.schedules : label if !(try(var.job_definitions[item.job_definition].runs_on == "fargate" || var.job_definitions[item.job_definition].architecture == null ? true : local.server_processors[var.job_queues[item.job_queue].compute_environments[0]] == var.job_definitions[item.job_definition].architecture, true))]) == 0
    error_message = "schedules job_definition on ec2 or eks has another architecture than the servers of its job_queue. Set instance_types of the environment (left out: default_arm64), or leave architecture out. Invalid: ${join(", ", [for label, item in var.schedules : label if !(try(var.job_definitions[item.job_definition].runs_on == "fargate" || var.job_definitions[item.job_definition].architecture == null ? true : local.server_processors[var.job_queues[item.job_queue].compute_environments[0]] == var.job_definitions[item.job_definition].architecture, true))])}."
  }

  validation {
    condition     = length([for label, item in var.schedules : label if !((length(item.command) == 0 && length(item.environment) == 0) || try(var.job_definitions[item.job_definition].runs_on != "eks" && var.job_definitions[item.job_definition].nodes == 1 && length(var.job_definitions[item.job_definition].sidecars) == 0, false))]) == 0
    error_message = "schedules command and environment need a job with one container and one node, not on eks. Use parameters. Invalid: ${join(", ", [for label, item in var.schedules : label if !((length(item.command) == 0 && length(item.environment) == 0) || try(var.job_definitions[item.job_definition].runs_on != "eks" && var.job_definitions[item.job_definition].nodes == 1 && length(var.job_definitions[item.job_definition].sidecars) == 0, false))])}."
  }

  validation {
    condition     = length([for label, item in var.schedules : label if !(length(setsubtract(keys(item.parameters), keys(try(var.job_definitions[item.job_definition].parameters, {})))) == 0)]) == 0
    error_message = "schedules parameters must have names of parameters in the job definition. Invalid: ${join(", ", [for label, item in var.schedules : label if !(length(setsubtract(keys(item.parameters), keys(try(var.job_definitions[item.job_definition].parameters, {})))) == 0)])}."
  }

  validation {
    condition     = length([for label, item in var.schedules : label if !(item.array_size == null ? true : item.array_size >= 2 && item.array_size <= 10000 && floor(item.array_size) == item.array_size)]) == 0
    error_message = "schedules array_size must be a whole number from 2 to 10000. Invalid: ${join(", ", [for label, item in var.schedules : label if !(item.array_size == null ? true : item.array_size >= 2 && item.array_size <= 10000 && floor(item.array_size) == item.array_size)])}."
  }

  validation {
    condition     = length([for label, item in var.schedules : label if !((item.share_identifier != null) == (try(var.job_queues[item.job_queue].scheduling_policy, null) != null) && (item.share_identifier == null ? true : can(regex("^[0-9A-Za-z]{1,255}$", item.share_identifier))))]) == 0
    error_message = "schedules share_identifier, letters and digits, is needed exactly when the queue has a scheduling_policy. Invalid: ${join(", ", [for label, item in var.schedules : label if !((item.share_identifier != null) == (try(var.job_queues[item.job_queue].scheduling_policy, null) != null) && (item.share_identifier == null ? true : can(regex("^[0-9A-Za-z]{1,255}$", item.share_identifier))))])}."
  }

  validation {
    condition     = length([for label, item in var.schedules : label if !(item.retry.max_age_seconds >= 60 && item.retry.max_age_seconds <= 86400 && item.retry.max_attempts >= 0 && item.retry.max_attempts <= 185)]) == 0
    error_message = "schedules retry takes max_age_seconds from 60 to 86400 and max_attempts from 0 to 185. Invalid: ${join(", ", [for label, item in var.schedules : label if !(item.retry.max_age_seconds >= 60 && item.retry.max_age_seconds <= 86400 && item.retry.max_attempts >= 0 && item.retry.max_attempts <= 185)])}."
  }
}

variable "events" {
  description = "Starts jobs when an event arrives, by your own label. pattern: event pattern as JSON. bus_name: an event bus of this account. environment_from_event and parameters_from_event: name to a path in the event, such as $.detail.object.key. attempts, array_size: for the job. retry is for starting the job. A queue with fair sharing cannot be used, because EventBridge sends no share identifier."
  type = map(object({
    pattern                = string
    bus_name               = optional(string, "default")
    job_queue              = string
    job_definition         = string
    environment_from_event = optional(map(string), {})
    parameters_from_event  = optional(map(string), {})
    attempts               = optional(number, null)
    array_size             = optional(number, null)
    enabled                = optional(bool, true)
    retry = optional(object({
      max_age_seconds = optional(number, 3600)
      max_attempts    = optional(number, 10)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.events : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))]) == 0
    error_message = "events labels start with a lowercase letter and have at most 18 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.events : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))])}."
  }

  validation {
    condition     = length([for label, item in var.events : label if !(try(var.job_definitions[item.job_definition].runs_on == "fargate" || var.job_definitions[item.job_definition].architecture == null ? true : local.server_processors[var.job_queues[item.job_queue].compute_environments[0]] == var.job_definitions[item.job_definition].architecture, true))]) == 0
    error_message = "events job_definition on ec2 or eks has another architecture than the servers of its job_queue. Set instance_types of the environment (left out: default_arm64), or leave architecture out. Invalid: ${join(", ", [for label, item in var.events : label if !(try(var.job_definitions[item.job_definition].runs_on == "fargate" || var.job_definitions[item.job_definition].architecture == null ? true : local.server_processors[var.job_queues[item.job_queue].compute_environments[0]] == var.job_definitions[item.job_definition].architecture, true))])}."
  }

  validation {
    condition     = length([for label, item in var.events : label if !(try(length(keys(jsondecode(item.pattern))) > 0 && length(item.pattern) <= 4096, false) && can(regex("^[A-Za-z0-9/_.-]{1,256}$", item.bus_name)))]) == 0
    error_message = "events pattern must be JSON such as jsonencode({ source = [\"aws.s3\"] }) with at most 4096 characters, and bus_name a name, not an ARN. Invalid: ${join(", ", [for label, item in var.events : label if !(try(length(keys(jsondecode(item.pattern))) > 0 && length(item.pattern) <= 4096, false) && can(regex("^[A-Za-z0-9/_.-]{1,256}$", item.bus_name)))])}."
  }

  validation {
    condition     = length([for label, item in var.events : label if !(try(var.job_definitions[item.job_definition].runs_on == var.compute_environments[var.job_queues[item.job_queue].compute_environments[0]].runs_on, false))]) == 0
    error_message = "events job_queue and job_definition must be labels of this module with the same runs_on. Invalid: ${join(", ", [for label, item in var.events : label if !(try(var.job_definitions[item.job_definition].runs_on == var.compute_environments[var.job_queues[item.job_queue].compute_environments[0]].runs_on, false))])}."
  }

  validation {
    condition     = length([for label, item in var.events : label if !(try(var.job_queues[item.job_queue].scheduling_policy, null) == null)]) == 0
    error_message = "events cannot use a queue with a scheduling_policy. Invalid: ${join(", ", [for label, item in var.events : label if !(try(var.job_queues[item.job_queue].scheduling_policy, null) == null)])}."
  }

  validation {
    condition     = length([for label, item in var.events : label if !(length(item.environment_from_event) == 0 || try(var.job_definitions[item.job_definition].runs_on != "eks" && var.job_definitions[item.job_definition].nodes == 1 && length(var.job_definitions[item.job_definition].sidecars) == 0, false))]) == 0
    error_message = "events environment_from_event needs a job with one container and one node, not on eks. Use parameters_from_event. Invalid: ${join(", ", [for label, item in var.events : label if !(length(item.environment_from_event) == 0 || try(var.job_definitions[item.job_definition].runs_on != "eks" && var.job_definitions[item.job_definition].nodes == 1 && length(var.job_definitions[item.job_definition].sidecars) == 0, false))])}."
  }

  validation {
    condition     = length([for label, item in var.events : label if !(length(item.environment_from_event) + length(item.parameters_from_event) <= 100 && alltrue([for name, path in merge(item.environment_from_event, item.parameters_from_event) : can(regex("^[A-Za-z_][A-Za-z0-9_]*$", name)) && startswith(path, "$.")]))]) == 0
    error_message = "events environment_from_event and parameters_from_event take at most 100 names with letters, digits and _, and paths that start with $. Invalid: ${join(", ", [for label, item in var.events : label if !(length(item.environment_from_event) + length(item.parameters_from_event) <= 100 && alltrue([for name, path in merge(item.environment_from_event, item.parameters_from_event) : can(regex("^[A-Za-z_][A-Za-z0-9_]*$", name)) && startswith(path, "$.")]))])}."
  }

  validation {
    condition     = length([for label, item in var.events : label if !(length(setsubtract(keys(item.parameters_from_event), keys(try(var.job_definitions[item.job_definition].parameters, {})))) == 0)]) == 0
    error_message = "events parameters_from_event must have names of parameters in the job definition. Invalid: ${join(", ", [for label, item in var.events : label if !(length(setsubtract(keys(item.parameters_from_event), keys(try(var.job_definitions[item.job_definition].parameters, {})))) == 0)])}."
  }

  validation {
    condition     = length([for label, item in var.events : label if !((item.attempts == null ? true : item.attempts >= 1 && item.attempts <= 10) && (item.array_size == null ? true : item.array_size >= 2 && item.array_size <= 10000))]) == 0
    error_message = "events attempts must be 1 to 10 and array_size 2 to 10000. Invalid: ${join(", ", [for label, item in var.events : label if !((item.attempts == null ? true : item.attempts >= 1 && item.attempts <= 10) && (item.array_size == null ? true : item.array_size >= 2 && item.array_size <= 10000))])}."
  }

  validation {
    condition     = length([for label, item in var.events : label if !(item.retry.max_age_seconds >= 60 && item.retry.max_age_seconds <= 86400 && item.retry.max_attempts >= 0 && item.retry.max_attempts <= 185)]) == 0
    error_message = "events retry takes max_age_seconds from 60 to 86400 and max_attempts from 0 to 185. Invalid: ${join(", ", [for label, item in var.events : label if !(item.retry.max_age_seconds >= 60 && item.retry.max_age_seconds <= 86400 && item.retry.max_attempts >= 0 && item.retry.max_attempts <= 185)])}."
  }
}

variable "encryption" {
  description = "Encryption of the job logs, the disks of the servers and the input of the schedules: customer_key uses kms_key_arn, aws_key uses keys of AWS. There is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Required while encryption is customer_key. With runs_on ec2 or eks the key must allow the Auto Scaling role, see the README. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "Set kms_key_arn with encryption customer_key, and leave it out with aws_key."
  }
}

variable "dead_letter_queue" {
  description = "Standard SQS queue for starts of schedules and events that failed after all retries: arn, and kms_key_arn when the queue has your own key. For events the policy of the queue must allow events.amazonaws.com, see the README."
  type = object({
    arn         = string
    kms_key_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.dead_letter_queue == null ? true : can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}$", var.dead_letter_queue.arn)) && (var.dead_letter_queue.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", var.dead_letter_queue.kms_key_arn)))
    error_message = "dead_letter_queue needs the arn of a standard SQS queue, not FIFO, and kms_key_arn must be the ARN of a KMS key."
  }
}


variable "logs" {
  description = "Log group of the jobs, with your key. It is there with every job definition on fargate or ec2: without it AWS writes the same logs to /aws/batch/job, unprotected and forever. retention_in_days = 0 keeps them forever."
  type = object({
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a value that CloudWatch Logs offers, such as 3, 7, 14, 30, 90 or 365. Got ${var.logs.retention_in_days}."
  }
}

variable "execution_role" {
  description = "Own role that AWS uses to start the containers: arn. Null makes one that may only pull the images, write the logs and read the secrets of this module."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.execution_role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.execution_role.arn))
    error_message = "execution_role.arn must be the ARN of an IAM role."
  }
}

variable "execution_policy_arns" {
  description = "More policies for the role that starts the containers."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.execution_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && (length(var.execution_policy_arns) == 0 || var.execution_role == null)
    error_message = "execution_policy_arns must be ARNs of IAM policies, and are not for an own execution_role."
  }
}

variable "execution_inline_policies" {
  description = "Own policies for the role that starts the containers: name to JSON."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = !contains(keys(var.execution_inline_policies), "start-containers") && (length(var.execution_inline_policies) == 0 || var.execution_role == null)
    error_message = "execution_inline_policies must not use the name start-containers, and are not for an own execution_role."
  }
}

variable "secrets_kms_key_arns" {
  description = "Keys of secrets that are not encrypted with kms_key_arn or the AWS key. The role that starts the containers may decrypt with them, only through Secrets Manager and SSM."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.secrets_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", arn))])
    error_message = "secrets_kms_key_arns must be ARNs of KMS keys."
  }
}

variable "server_role" {
  description = "Own role of the servers with runs_on ec2: arn. Null makes one with the policy of AWS for ECS servers."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.server_role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.server_role.arn))
    error_message = "server_role.arn must be the ARN of an IAM role."
  }
}

variable "server_policy_arns" {
  description = "More policies for the role of the servers. Every job on these servers can use them, so prefer the rights of the job definition."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.server_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && (length(var.server_policy_arns) == 0 || var.server_role == null)
    error_message = "server_policy_arns must be ARNs of IAM policies, and are not for an own server_role."
  }
}

variable "session_manager" {
  description = "Lets people log in to servers with runs_on ec2 through Session Manager. Off by default, because jobs on the servers get the same rights, also to read SSM parameters."
  type        = bool
  default     = false
  nullable    = false
}

variable "start_policy_arns" {
  description = "More policies for the role that starts jobs for schedules and events."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.start_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "start_policy_arns must be ARNs of IAM policies."
  }
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary for the roles that the module makes."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be null or the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys for each queue: <label>_failed_jobs (1 in 5 minutes), <label>_slow_start (15 minutes, in milliseconds) and, only with an entry in thresholds, <label>_long_jobs (milliseconds). schedules_failed, and <label>_not_started for each event. disabled skips single keys, thresholds changes them."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}

variable "alerts" {
  description = "Messages about jobs, by label, to an SNS topic that allows events.amazonaws.com. events: failed, succeeded, running and queue_blocked, by default failed and queue_blocked. job_queues: only these labels, all when null. enabled = false pauses it."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["failed", "queue_blocked"])
    job_queues    = optional(set(string), null)
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.alerts : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))]) == 0
    error_message = "alerts labels start with a lowercase letter and have at most 18 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.alerts : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))])}."
  }

  validation {
    condition     = length([for label, item in var.alerts : label if !(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)))]) == 0
    error_message = "alerts sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid: ${join(", ", [for label, item in var.alerts : label if !(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)))])}."
  }

  validation {
    condition     = length([for label, item in var.alerts : label if !(length(item.events) > 0 && length(setsubtract(item.events, ["failed", "succeeded", "running", "queue_blocked"])) == 0)]) == 0
    error_message = "alerts events must be at least one of failed, succeeded, running and queue_blocked. Invalid: ${join(", ", [for label, item in var.alerts : label if !(length(item.events) > 0 && length(setsubtract(item.events, ["failed", "succeeded", "running", "queue_blocked"])) == 0)])}."
  }

  validation {
    condition     = length([for label, item in var.alerts : label if !(item.job_queues == null ? true : length(item.job_queues) > 0 && length(setsubtract(item.job_queues, keys(var.job_queues))) == 0)]) == 0
    error_message = "alerts job_queues must be labels of job_queues. Invalid: ${join(", ", [for label, item in var.alerts : label if !(item.job_queues == null ? true : length(item.job_queues) > 0 && length(setsubtract(item.job_queues, keys(var.job_queues))) == 0)])}."
  }
}
