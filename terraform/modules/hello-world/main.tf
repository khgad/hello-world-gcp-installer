resource "google_service_account" "frontend" {
  project      = var.project_id
  account_id   = "${var.name}-frontend"
  display_name = "${var.name} front end"
}

resource "google_service_account" "backend" {
  project      = var.project_id
  account_id   = "${var.name}-backend"
  display_name = "${var.name} back end"
}

resource "google_firestore_database" "main" {
  project                 = var.project_id
  name                    = var.firestore_database
  location_id             = var.region
  type                    = "FIRESTORE_NATIVE"
  delete_protection_state = "DELETE_PROTECTION_DISABLED"
  deletion_policy         = "DELETE"
}

resource "google_firestore_document" "message" {
  project     = var.project_id
  database    = google_firestore_database.main.name
  collection  = "messages"
  document_id = "hello"
  fields      = jsonencode({ text = { stringValue = "Hello world" } })

  lifecycle {
    ignore_changes = [fields]
  }
}

resource "google_project_iam_member" "backend_reads_database" {
  project = var.project_id
  role    = "roles/datastore.viewer"
  member  = "serviceAccount:${google_service_account.backend.email}"

  condition {
    title      = "${var.name}-database-only"
    expression = "resource.name == \"projects/${var.project_id}/databases/${google_firestore_database.main.name}\""
  }
}

resource "google_cloud_run_v2_service" "backend" {
  project             = var.project_id
  name                = "${var.name}-backend"
  location            = var.region
  labels              = var.labels
  deletion_protection = false

  template {
    service_account = google_service_account.backend.email

    scaling {
      max_instance_count = 3
    }

    containers {
      image = var.backend_image

      env {
        name  = "FIRESTORE_DATABASE"
        value = google_firestore_database.main.name
      }

      startup_probe {
        period_seconds    = 2
        timeout_seconds   = 2
        failure_threshold = 30

        http_get {
          path = "/health"
        }
      }
    }
  }
}

resource "google_cloud_run_v2_service_iam_member" "frontend_calls_backend" {
  project  = var.project_id
  location = google_cloud_run_v2_service.backend.location
  name     = google_cloud_run_v2_service.backend.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.frontend.email}"
}

resource "google_cloud_run_v2_service" "frontend" {
  project              = var.project_id
  name                 = "${var.name}-frontend"
  location             = var.region
  labels               = var.labels
  deletion_protection  = false
  invoker_iam_disabled = true

  template {
    service_account = google_service_account.frontend.email

    scaling {
      max_instance_count = 3
    }

    containers {
      image = var.frontend_image

      env {
        name  = "BACKEND_URL"
        value = google_cloud_run_v2_service.backend.uri
      }

      startup_probe {
        period_seconds    = 2
        timeout_seconds   = 2
        failure_threshold = 30

        http_get {
          path = "/health"
        }
      }
    }
  }
}
