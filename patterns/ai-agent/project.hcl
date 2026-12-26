locals {
  application = "shop"

  # What the agent is belongs to the code, so it is the same everywhere.
  system_prompt = "You help the customers of a shop. Answer only from the documents, and say so when you do not find an answer."
  tools         = {}
}
