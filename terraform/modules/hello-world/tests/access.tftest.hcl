mock_provider "google" {}

variables {
  project_id     = "test-project"
  region         = "europe-west1"
  frontend_image = "registry/hello-world-frontend:test"
  backend_image  = "registry/hello-world-backend:test"
}

run "access_rules" {
  assert {
    condition     = google_cloud_run_v2_service.frontend.invoker_iam_disabled == true
    error_message = "The front end must be public."
  }

  assert {
    condition     = google_cloud_run_v2_service.backend.invoker_iam_disabled != true
    error_message = "The back end must be private."
  }

  assert {
    condition     = google_cloud_run_v2_service_iam_member.frontend_calls_backend.member == "serviceAccount:${google_service_account.frontend.email}"
    error_message = "Only the front end service account may call the back end."
  }

  assert {
    condition     = google_project_iam_member.backend_reads_database.role == "roles/datastore.viewer"
    error_message = "The back end must only read the database."
  }

  assert {
    condition     = strcontains(google_project_iam_member.backend_reads_database.condition[0].expression, "projects/test-project/databases/(default)")
    error_message = "The back end must only reach its own database."
  }
}

run "uses_the_given_database_name" {
  variables {
    firestore_database = "customer-db"
  }

  assert {
    condition     = google_firestore_database.main.name == "customer-db"
    error_message = "The database must use the given name."
  }

  assert {
    condition     = one(google_cloud_run_v2_service.backend.template[0].containers[0].env).value == "customer-db"
    error_message = "The back end must receive the given database name."
  }

  assert {
    condition     = strcontains(google_project_iam_member.backend_reads_database.condition[0].expression, "/databases/customer-db")
    error_message = "The back end must only reach the given database."
  }
}

run "rejects_invalid_database_name" {
  command = plan

  variables {
    firestore_database = "My_DB"
  }

  expect_failures = [var.firestore_database]
}

run "rejects_invalid_name" {
  command = plan

  variables {
    name = "Hello_World"
  }

  expect_failures = [var.name]
}
