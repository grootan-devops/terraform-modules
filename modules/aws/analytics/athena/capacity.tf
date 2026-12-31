resource "aws_cloudcontrolapi_resource" "capacity" {
  count = var.capacity == null ? 0 : 1

  type_name = "AWS::Athena::CapacityReservation"

  desired_state = jsonencode({
    Name       = local.rendered_name
    TargetDpus = var.capacity.dpus
    CapacityAssignmentConfiguration = {
      CapacityAssignments = [{ WorkgroupNames = concat([aws_athena_workgroup.this.name], var.capacity.other_workgroups) }]
    }
    Tags = [for key, value in local.tags : { Key = key, Value = value }]
  })
}
