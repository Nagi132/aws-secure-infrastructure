
output "vpc_id" {
  description = "ID of the deployed VPC"
  value       = aws_vpc.main.id
}

output "vpc_cidr" {
  description = "CIDR block of the deployed VPC"
  value       = aws_vpc.main.cidr_block
}

output "subnet_ids" {
  description = "IDs of all deployed subnets"

  value = {
    for name, subnet in aws_subnet.main :
    name => subnet.id
  }
}

output "s3_endpoint_id" {
  description = "S3 Gateway Endpoint ID"
  value       = aws_vpc_endpoint.s3.id
}

output "private_workload_security_group_id" {
  description = "Security group ID for private workloads"
  value       = aws_security_group.private_workload.id
}

output "data_bucket_name" {
  description = "Name of the secure S3 data bucket"
  value       = aws_s3_bucket.data.id
}

output "lambda_role_arn" {
  description = "ARN of the Lambda execution role"
  value       = aws_iam_role.lambda.arn
}
