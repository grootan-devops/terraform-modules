locals {
  application = "shop"

  # Everything lives in the home Region. The second one has a copy of prod, close to customers far away.
  home_region   = "eu-west-1"
  second_region = "us-east-1"

  # Off at the first apply. Turn them on in env.hcl later, each when it is ready: people_ready when somebody turned on IAM Identity Center,
  # lake_ready when the security account is the administrator of Security Lake, and members_ready when all networks asked the hub to let
  # them in. The check tries them together.
  second_step = {
    people_ready  = true
    lake_ready    = true
    members_ready = true
  }

  # The company account makes the others, each with a mail address of its own. After that their IDs come here and into envs/*/env.hcl.
  account_ids = {
    company  = "111122223333"
    network  = "222233334444"
    security = "333344445555"
    dev      = "444455556666"
    prod     = "555566667777"
  }
  account_emails = {
    network  = "aws-network@example.com"
    security = "aws-security@example.com"
    dev      = "aws-dev@example.com"
    prod     = "aws-prod@example.com"
  }

  # The public domain of the company. Its zone is in the network account.
  parent_zone = { id = "Z0123456789ABCDEFGHIJ", name = "example.com" }

  # Who may use which addresses. No two networks of the company ever have the same ones, so all of them can meet one day.
  address_plan = {
    company     = "10.0.0.0/8"
    home        = "10.0.0.0/11"
    second      = "10.32.0.0/11"
    home_shared = "10.0.0.0/14"
    home_dev    = "10.4.0.0/14"
    home_prod   = "10.8.0.0/14"
    second_prod = "10.40.0.0/14"
  }

  # Private ways to AWS for all accounts of the home Region, paid once by the hour.
  shared_endpoints = ["ecr.api", "ecr.dkr", "logs", "secretsmanager", "sts"]

  # Repositories for images in the network account. dev and prod read them, in both Regions.
  images = ["shop/web"]

  # Security logs of all accounts in one place. Each one costs by size.
  lake_sources = ["CLOUD_TRAIL_MGMT", "ROUTE53", "VPC_FLOW"]

  # What the shop in the containers listens to, the path that answers 200, and the port of the back office.
  app_port    = 8080
  health_path = "/health"
  office_port = 8080

  database_engine_version = "17.7"
}
