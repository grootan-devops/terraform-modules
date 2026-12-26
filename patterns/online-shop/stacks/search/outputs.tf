output "search" {
  description = "What the pods of the search need: their role, the address of the collection, and the place of the vectors."
  type        = object({ role_arn = string, endpoint = string, collection_name = string, vectors_bucket = string, embedding_model = string })
  value = {
    role_arn        = module.search_role.arn
    endpoint        = module.products.endpoint
    collection_name = module.products.name
    vectors_bucket  = module.similar.name
    embedding_model = var.embedding_model
  }
}
