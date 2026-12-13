output "email" {
  description = "Service account email."
  value       = google_service_account.this.email
}

output "id" {
  description = "Fully qualified service account name (projects/<p>/serviceAccounts/<email>)."
  value       = google_service_account.this.name
}
