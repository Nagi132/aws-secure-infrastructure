
variable "project_name" {
  description = "Name prefix for network resources"
  type        = string
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC"
  type        = string
}

variable "subnets" {
  description = "Subnet configurations"

  type = map(object({
    cidr = string
    az   = string
    tier = string
  }))
}
