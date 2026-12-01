
resource "aws_security_group" "private_workload" {
  name        = "${var.project_name}-private-workload-sg"
  description = "Security group for private workloads"
  vpc_id      = module.network.vpc_id

  tags = {
    Name        = "${var.project_name}-private-workload-sg"
    Environment = "Lab"
    ManagedBy   = "Terraform"
  }
}

resource "aws_vpc_security_group_egress_rule" "s3_https" {
  security_group_id = aws_security_group.private_workload.id

  description    = "Allow HTTPS to Amazon S3"
  prefix_list_id = aws_vpc_endpoint.s3.prefix_list_id

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443
}
