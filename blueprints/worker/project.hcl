locals {
  application = "shop"

  # Longest run of one job, at most 900. Longer jobs need compute/batch.
  longest_job_seconds = 300

  # Off at the first apply. Turn it on in env.hcl after the first release of your code. The proof tries both.
  second_step = {
    take_jobs = true
  }

  schedules = {
    clean-up = { expression = "cron(0 3 * * ? *)", timezone = "Europe/Berlin" }
  }
}
