terraform {
  backend "s3" {
    bucket       = "secure-lab-tfstate-9e94b66addd13f6a90e96c4bcf"
    key          = "lab/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}