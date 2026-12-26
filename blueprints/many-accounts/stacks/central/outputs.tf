output "trail_arn" {
  description = "Trail that records all accounts and Regions."
  type        = string
  value       = module.trail.arn
}
