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

variable "name" {
  description = "Prefix for the resource names."
  type        = string
  default     = "hello-world"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,18}[a-z0-9]$", var.name))
    error_message = "Use 4 to 20 lowercase letters, numbers or hyphens. Start with a letter and do not end with a hyphen."
  }
}

variable "firestore_database" {
  description = "Name of the Firestore database to create."
  type        = string
  default     = "(default)"

  validation {
    condition     = var.firestore_database == "(default)" || can(regex("^[a-z][a-z0-9-]{2,61}[a-z0-9]$", var.firestore_database))
    error_message = "Use (default), or 4 to 63 lowercase letters, numbers or hyphens. Start with a letter and do not end with a hyphen."
  }
}

variable "labels" {
  description = "Labels for the Cloud Run services."
  type        = map(string)
  default     = {}
}
