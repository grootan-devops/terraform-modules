provider "aws" {}

variables {
  application = "detective-sbx"
  environment = "dev"
  name        = "graph"
}

run "graph" {
  assert {
    condition     = can(regex(":detective:.*:graph:[0-9a-f]{32}$", output.arn))
    error_message = "Detective must return the ARN of the graph."
  }
}
