provider "aws" {
  region = "us-east-1"
}

# Create VPC
module "vpc" {
  source = "../../aws/vpc"

  name               = "example-vpc"
  cidr_block         = "10.0.0.0/16"
  availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]
  
  public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnet_cidrs = ["10.0.10.0/24", "10.0.11.0/24", "10.0.12.0/24"]
  
  enable_nat_gateway = true
  single_nat_gateway = false
  
  tags = {
    Environment = "example"
    ManagedBy   = "terraform"
  }
}

# Create S3 buckets
module "app_bucket" {
  source = "../../aws/s3"

  bucket_name         = "my-app-data-${random_id.suffix.hex}"
  versioning_enabled  = true
  encryption_enabled  = true
  block_public_access = true

  lifecycle_rules = [
    {
      id      = "archive-old-versions"
      enabled = true
      prefix  = ""
      
      noncurrent_version_expiration = {
        days = 90
      }
    },
    {
      id      = "transition-to-glacier"
      enabled = true
      prefix  = "archives/"
      
      transition = [
        {
          days          = 30
          storage_class = "STANDARD_IA"
        },
        {
          days          = 90
          storage_class = "GLACIER"
        }
      ]
    }
  ]

  tags = {
    Environment = "example"
    Purpose     = "application-data"
  }
}

module "logs_bucket" {
  source = "../../aws/s3"

  bucket_name         = "my-app-logs-${random_id.suffix.hex}"
  versioning_enabled  = false
  encryption_enabled  = true
  block_public_access = true

  lifecycle_rules = [
    {
      id      = "expire-old-logs"
      enabled = true
      prefix  = ""
      
      expiration = {
        days = 30
      }
    }
  ]

  tags = {
    Environment = "example"
    Purpose     = "logs"
  }
}

# Random suffix for unique bucket names
resource "random_id" "suffix" {
  byte_length = 4
}

# Outputs
output "vpc_id" {
  description = "The ID of the VPC"
  value       = module.vpc.vpc_id
}

output "app_bucket_name" {
  description = "Name of the application data bucket"
  value       = module.app_bucket.bucket_id
}

output "logs_bucket_name" {
  description = "Name of the logs bucket"
  value       = module.logs_bucket.bucket_id
}
