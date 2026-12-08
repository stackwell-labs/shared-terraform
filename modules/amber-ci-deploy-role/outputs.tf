output "role_arn" {
  description = "ARN of the deploy role: the `role` of the job's `deploy = { role, region }`."
  value       = aws_iam_role.deploy.arn
}

output "role_name" {
  description = "Name of the deploy role."
  value       = aws_iam_role.deploy.name
}

output "oidc_provider_arn" {
  description = "ARN of the amber-ci OIDC provider (created or passed in)."
  value       = local.provider_arn
}

output "trust_subject" {
  description = "The one token `sub` the role's trust accepts, matched exactly."
  value       = local.subject
}
