output "id" {
  description = "ID of the account that has these settings."
  type        = string
  value       = data.aws_caller_identity.current.account_id
}

output "failure_tests_stopped" {
  description = "True while safety_lever stops every failure test, false when it allows them. Null when the module does not touch it."
  type        = bool
  value       = one([for lever in aws_fis_safety_lever_state.this : lever.state[0].status == "engaged"])
}
