output "frontend_url" {
  description = "Public address of the application."
  value       = module.hello_world.frontend_url
}

output "backend_url" {
  description = "Address of the private back end."
  value       = module.hello_world.backend_url
}
