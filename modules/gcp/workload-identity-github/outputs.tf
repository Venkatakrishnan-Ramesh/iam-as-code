output "provider_name" {
  description = "Full provider resource name; set it as workload_identity_provider in google-github-actions/auth."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "pool_name" {
  description = "Full pool resource name."
  value       = google_iam_workload_identity_pool.this.name
}
