locals {
  application = "shop"

  # Names before the @ that take documents. Mail to every other address is refused.
  mailboxes = ["documents"]

  # Language of the three functions.
  runtime = "python3.14"

  # Longest run of one function, at most 900. The check of one mail must end in this time too.
  longest_run_seconds = 300

  # Off at the first apply. Turn them on in env.hcl, first take_jobs and then receive_mail. The proof tries both.
  second_step = {
    take_jobs    = true
    receive_mail = true
  }
}
