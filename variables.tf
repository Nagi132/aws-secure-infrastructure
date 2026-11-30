
variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name prefix for AWS resources"
  type        = string
  default     = "secure-lab"
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}


variable "subnets" {
  description = "Subnet configurations"

  type = map(object({
    cidr = string
    az   = string
    tier = string
  }))

  default = {
    public-a = {
      cidr = "10.0.1.0/24"
      az   = "us-east-1a"
      tier = "public"
    }
    public-b = {
      cidr = "10.0.2.0/24"
      az   = "us-east-1b"
      tier = "public"
    }
    private-a = {
      cidr = "10.0.11.0/24"
      az   = "us-east-1a"
      tier = "private"
    }
    private-b = {
      cidr = "10.0.12.0/24"
      az   = "us-east-1b"
      tier = "private"
    }
  }
}
