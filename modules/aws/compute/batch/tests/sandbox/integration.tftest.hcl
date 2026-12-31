provider "aws" {
  region = "us-east-1"
}

variables {
  application = "batch-sbx"
  environment = "dev"
  name        = "it"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    cidr_block = "10.94.0.0/16"
    encryption = "aws_key"
    subnets    = { jobs = { type = "isolated", cidr_blocks = { us-east-1a = "10.94.0.0/24", us-east-1b = "10.94.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../../network/security-group"
  }

  variables {
    description = "Batch sandbox test"
    vpc_id      = run.setup_vpc.id
  }
}

run "jobs" {
  state_key = "jobs"

  variables {
    encryption = "aws_key"

    compute_environments = {
      main    = { subnet_ids = run.setup_vpc.subnet_ids["jobs"], security_group_ids = [run.setup_security_group.id], max_vcpus = 1 }
      servers = { runs_on = "ec2", subnet_ids = run.setup_vpc.subnet_ids["jobs"], security_group_ids = [run.setup_security_group.id], max_vcpus = 2, spot = true, detailed_monitoring = true }
    }

    scheduling_policies = { teams = { weights = { a = 0.5 } } }

    job_queues = {
      main    = { compute_environments = ["main"], cancel_stuck_after = { no_capacity = 600, too_big = 600, wrong_requirements = 600 } }
      servers = { compute_environments = ["servers"], scheduling_policy = "teams" }
    }

    job_definitions = {
      hello    = { image = "public.ecr.aws/docker/library/busybox:stable", command = ["echo", "hello"], volumes = { scratch = { path = "/tmp" } } }
      sidecar  = { image = "public.ecr.aws/docker/library/busybox:stable", vcpus = 0.5, memory_mib = 1024, architecture = "x86_64", sidecars = { helper = { image = "public.ecr.aws/docker/library/busybox:stable", vcpus = 0.5, memory_mib = 1024 } } }
      parallel = { image = "public.ecr.aws/docker/library/busybox:stable", runs_on = "ec2", nodes = 2 }
      cluster  = { image = "public.ecr.aws/docker/library/busybox:stable", runs_on = "eks", user = "1000:3000", run_as_non_root = true, memory_mib = 2048, volumes = { cache = { path = "/cache", in_memory = true, size_gib = 1 } } }
    }

    schedules = { yearly = { expression = "cron(0 0 1 1 ? *)", job_queue = "main", job_definition = "hello", environment = { FROM = "schedule" }, enabled = false } }
    events    = { uploads = { pattern = "{\"source\":[\"batch-sbx\"]}", job_queue = "main", job_definition = "hello", environment_from_event = { KEY = "$.detail.key" } } }
  }

  assert {
    condition     = alltrue([for environment in aws_batch_compute_environment.this : environment.status == "VALID"])
    error_message = "Both environments must be valid."
  }

  assert {
    condition     = alltrue([for definition in aws_batch_job_definition.this : definition.revision >= 1])
    error_message = "AWS must accept every kind of job definition."
  }
}

run "no_change" {
  state_key = "jobs"
  command   = plan

  variables {
    encryption = "aws_key"

    compute_environments = {
      main    = { subnet_ids = run.setup_vpc.subnet_ids["jobs"], security_group_ids = [run.setup_security_group.id], max_vcpus = 1 }
      servers = { runs_on = "ec2", subnet_ids = run.setup_vpc.subnet_ids["jobs"], security_group_ids = [run.setup_security_group.id], max_vcpus = 2, spot = true, detailed_monitoring = true }
    }

    scheduling_policies = { teams = { weights = { a = 0.5 } } }

    job_queues = {
      main    = { compute_environments = ["main"], cancel_stuck_after = { no_capacity = 600, too_big = 600, wrong_requirements = 600 } }
      servers = { compute_environments = ["servers"], scheduling_policy = "teams" }
    }

    job_definitions = {
      hello    = { image = "public.ecr.aws/docker/library/busybox:stable", command = ["echo", "hello"], volumes = { scratch = { path = "/tmp" } } }
      sidecar  = { image = "public.ecr.aws/docker/library/busybox:stable", vcpus = 0.5, memory_mib = 1024, architecture = "x86_64", sidecars = { helper = { image = "public.ecr.aws/docker/library/busybox:stable", vcpus = 0.5, memory_mib = 1024 } } }
      parallel = { image = "public.ecr.aws/docker/library/busybox:stable", runs_on = "ec2", nodes = 2 }
      cluster  = { image = "public.ecr.aws/docker/library/busybox:stable", runs_on = "eks", user = "1000:3000", run_as_non_root = true, memory_mib = 2048, volumes = { cache = { path = "/cache", in_memory = true, size_gib = 1 } } }
    }

    schedules = { yearly = { expression = "cron(0 0 1 1 ? *)", job_queue = "main", job_definition = "hello", environment = { FROM = "schedule" }, enabled = false } }
    events    = { uploads = { pattern = "{\"source\":[\"batch-sbx\"]}", job_queue = "main", job_definition = "hello", environment_from_event = { KEY = "$.detail.key" } } }
  }

  assert {
    condition     = output.job_queue_arns["main"] == run.jobs.job_queue_arns["main"] && aws_batch_job_definition.this["hello"].revision >= 1
    error_message = "A second plan must not change the queue or the job definition."
  }
}
