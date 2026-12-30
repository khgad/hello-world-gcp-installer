provider "google" {
  project               = var.project_id
  region                = var.region
  billing_project       = var.project_id
  user_project_override = true
}

module "hello_world" {
  source = "./modules/hello-world"

  project_id         = var.project_id
  region             = var.region
  frontend_image     = var.frontend_image
  backend_image      = var.backend_image
  firestore_database = var.firestore_database
}
