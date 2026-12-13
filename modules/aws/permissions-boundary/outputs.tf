output "arn" {
  description = "ARN of the boundary policy; pass it as permissions_boundary_arn."
  value       = aws_iam_policy.boundary.arn
}
