variable "project_id" {
  description = "Project to install the application in."
  type        = string
}

variable "region" {
  description = "Region for Cloud Run and Firestore."
  type        = string
}

variable "frontend_image" {
  description = "Full path of the front end image, including the tag."
  type        = string
}

variable "backend_image" {
  description = "Full path of the back end image, including the tag."
  type        = string
}

variable "firestore_database" {
  description = "Name of the Firestore database to create."
  type        = string
  default     = "(default)"
}
