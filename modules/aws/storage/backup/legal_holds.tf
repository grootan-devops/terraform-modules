resource "aws_cloudcontrolapi_resource" "legal_hold" {
  for_each = var.legal_holds

  type_name     = "AWS::Backup::LegalHold"
  desired_state = jsonencode(local.legal_holds[each.key])

  lifecycle {
    create_before_destroy = true

    postcondition {
      condition     = !contains(["CANCELING", "CANCELED"], try(jsondecode(self.properties).Status, ""))
      error_message = "legal_holds[\"${each.key}\"] was released outside Terraform, so its backups can be deleted again. Take the entry away if that is right, or give it another label to make a new hold."
    }
  }
}
