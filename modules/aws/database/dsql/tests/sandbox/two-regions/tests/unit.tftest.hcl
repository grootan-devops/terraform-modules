mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_dsql_cluster" {
    defaults = { identifier = "abcde1f234ghijklmnop5qr6st", arn = "arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st", vpc_endpoint_service_name = "com.amazonaws.us-east-1.dsql-fnh4" }
  }
}

mock_provider "aws" {
  alias = "second"

  mock_data "aws_region" {
    defaults = { region = "us-east-2" }
  }

  mock_resource "aws_dsql_cluster" {
    defaults = { identifier = "fghij1f234ghijklmnop5qr6st", arn = "arn:aws:dsql:us-east-2:111122223333:cluster/fghij1f234ghijklmnop5qr6st", vpc_endpoint_service_name = "com.amazonaws.us-east-2.dsql-abcd" }
  }
}

variables {
  witness_region      = "us-west-2"
  deletion_protection = true
}

run "both_in_one_run" {
  command = apply

  assert {
    condition     = output.arns == tolist(["arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st", "arn:aws:dsql:us-east-2:111122223333:cluster/fghij1f234ghijklmnop5qr6st"])
    error_message = "Both clusters must be made in one run."
  }

  assert {
    condition     = output.endpoints == tolist(["abcde1f234ghijklmnop5qr6st.dsql.us-east-1.on.aws", "fghij1f234ghijklmnop5qr6st.dsql.us-east-2.on.aws"])
    error_message = "Each cluster must have the host name of its Region."
  }
}
