mock_provider "aws" {}

variables {
  zone = "us-east-1a"
}

run "surroundings" {
  command = plan

  assert {
    condition     = aws_ec2_capacity_reservation.this.instance_count == 1 && aws_ec2_capacity_reservation.this.instance_match_criteria == "targeted" && aws_ec2_capacity_reservation.this.availability_zone == "us-east-1a"
    error_message = "The helper reserves one server in the given zone, only for who names the reservation."
  }

  assert {
    condition     = aws_placement_group.this.strategy == "spread" && aws_ec2_managed_prefix_list.this.max_entries == 1
    error_message = "The helper makes a spread group, and a prefix list that counts as one rule."
  }
}
