output "frontend_url" {
  description = "Public address of the application."
  value       = google_cloud_run_v2_service.frontend.uri
}

output "backend_url" {
  description = "Address of the private back end."
  value       = google_cloud_run_v2_service.backend.uri
}

output "frontend_service_account" {
  description = "Service account of the front end."
  value       = google_service_account.frontend.email
}

output "backend_service_account" {
  description = "Service account of the back end."
  value       = google_service_account.backend.email
}

output "firestore_database" {
  description = "Name of the Firestore database."
  value       = google_firestore_database.main.name
}
