output "deploy_role_arns" {
  description = "GitHub の Environment（stg・prd）の Variables に AWS_DEPLOY_ROLE_ARN として登録する値。"
  value       = { for environment, role in aws_iam_role.deploy : environment => role.arn }
}
