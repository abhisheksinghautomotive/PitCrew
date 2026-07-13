output "s3_bucket_name" {
  description = "The name of the S3 bucket created for Terraform remote state"
  value       = aws_s3_bucket.state.id
}

output "dynamodb_table_name" {
  description = "The name of the DynamoDB lock table"
  value       = aws_dynamodb_table.lock.name
}
