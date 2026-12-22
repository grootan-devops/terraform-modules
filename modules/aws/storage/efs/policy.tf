# Always present: destroying it restores the EFS default policy, which allows anonymous access
# through any mount target.
resource "aws_efs_file_system_policy" "this" {
  file_system_id                     = aws_efs_file_system.this.id
  policy                             = local.policy_json
  bypass_policy_lockout_safety_check = false

  lifecycle {
    # L6
    precondition {
      condition     = length(local.policy_json) <= 20000
      error_message = "The file system policy is ${length(local.policy_json)} characters. Allowed: at most 20,000 (EFS limit). Group client_role_arns into fewer access levels or access points, or use fewer roles."
    }
  }
}
