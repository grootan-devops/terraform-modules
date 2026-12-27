provider "aws" {
  region = "us-east-1"
}

variables {
  application = "dax-sbx"
  environment = "dev"
  name        = "it"
  node_type   = "dax.t3.small"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    name       = "vpc"
    cidr_block = "10.90.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { cache = { type = "isolated", cidr_blocks = { us-east-1a = "10.90.0.0/24", us-east-1b = "10.90.1.0/24", us-east-1c = "10.90.2.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security-group"

  module {
    source = "../../network/security-group"
  }

  variables {
    name        = "cache"
    description = "DAX sandbox test"
    vpc_id      = run.setup_vpc.id
    ingress     = { vpc = { cidr_ipv4 = "10.90.0.0/16", from_port = 9111 } }
  }
}

run "one_node" {
  variables {
    node_count         = 1
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    tables             = { orders = { arn = "arn:aws:dynamodb:us-east-1:${split(":", run.setup_vpc.arn)[4]}:table/dax-sbx-orders", indexes = ["by-customer"] } }
  }

  assert {
    condition     = output.arn == "arn:aws:dax:us-east-1:${split(":", run.setup_vpc.arn)[4]}:cache/dax-sbx-dev-it" && output.port == 9111
    error_message = "AWS must create a cluster with TLS on port 9111."
  }

  assert {
    condition     = can(regex("^daxs://dax-sbx-dev-it\\.[a-z0-9]+\\.dax-clusters\\.us-east-1\\.amazonaws\\.com$", output.endpoint))
    error_message = "The endpoint must have the form of the AWS docs. Got ${output.endpoint}."
  }

  assert {
    condition     = aws_dax_cluster.this.server_side_encryption[0].enabled && length(aws_dax_cluster.this.nodes) == 1
    error_message = "AWS must encrypt the node."
  }
}

run "no_change" {
  command = plan

  variables {
    node_count         = 1
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    tables             = { orders = { arn = "arn:aws:dynamodb:us-east-1:${split(":", run.setup_vpc.arn)[4]}:table/dax-sbx-orders", indexes = ["by-customer"] } }
  }

  assert {
    condition     = output.arn == run.one_node.arn && output.endpoint == run.one_node.endpoint
    error_message = "A second plan must keep the cluster."
  }
}

run "changes_in_place" {
  variables {
    description        = "changed"
    node_count         = 1
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    item_ttl_seconds   = 0
    query_ttl_seconds  = 0.5
    maintenance_window = "sun:03:00-sun:04:00"
    alarms             = { create = true, thresholds = { connections = 100, errors = 10, evicted_bytes = 1, hit_rate = 50 } }
    tables = {
      orders = { arn = "arn:aws:dynamodb:us-east-1:${split(":", run.setup_vpc.arn)[4]}:table/dax-sbx-orders", access = "read_write" }
    }
  }

  assert {
    condition     = length(output.alarm_arns) == 11
    error_message = "AWS must accept every alarm."
  }
}

run "more_nodes" {
  variables {
    description        = "changed"
    node_count         = 3
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    item_ttl_seconds   = 0
    query_ttl_seconds  = 0.5
    maintenance_window = "sun:03:00-sun:04:00"
    alarms             = { create = true, thresholds = { connections = 100, errors = 10, evicted_bytes = 1, hit_rate = 50 } }
    tables = {
      orders = { arn = "arn:aws:dynamodb:us-east-1:${split(":", run.setup_vpc.arn)[4]}:table/dax-sbx-orders", access = "read_write" }
    }
  }

  assert {
    condition     = output.endpoint == run.one_node.endpoint && length(distinct(aws_dax_cluster.this.nodes[*].availability_zone)) == 3
    error_message = "AWS must keep the cluster and spread three nodes over three zones."
  }
}

run "back_again" {
  variables {
    description        = "changed"
    node_count         = 1
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    tables             = { orders = { arn = "arn:aws:dynamodb:us-east-1:${split(":", run.setup_vpc.arn)[4]}:table/dax-sbx-orders" } }
  }

  assert {
    condition     = output.endpoint == run.one_node.endpoint && length(aws_dax_cluster.this.nodes) == 1 && length(output.alarm_arns) == 0
    error_message = "Going back must keep the cluster and remove the nodes and alarms."
  }
}
