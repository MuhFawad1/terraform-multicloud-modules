# Multi-Cloud Terraform Modules

[![Terraform](https://img.shields.io/badge/Terraform-1.0+-623CE4?logo=terraform)](https://www.terraform.io/)
[![AWS](https://img.shields.io/badge/AWS-Supported-FF9900?logo=amazon-aws)](https://aws.amazon.com/)
[![GCP](https://img.shields.io/badge/GCP-Supported-4285F4?logo=google-cloud)](https://cloud.google.com/)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

Production-ready Terraform modules for provisioning cloud infrastructure on AWS and GCP. These modules follow best practices for security, scalability, and maintainability.

## 🎯 Features

- **Multi-Cloud Support**: Consistent module interface for AWS and GCP
- **Production-Ready**: Battle-tested configurations with security best practices
- **Well-Documented**: Clear examples and comprehensive variable descriptions
- **Tested**: Automated validation with GitHub Actions
- **Modular Design**: Composable modules for building complex infrastructure

## 📁 Repository Structure

```
terraform-multicloud-modules/
├── aws/                    # AWS modules
│   ├── vpc/               # VPC with subnets, NAT gateways, route tables
│   ├── eks/               # Amazon EKS cluster with managed node groups
│   ├── rds/               # RDS instances with backup and encryption
│   ├── s3/                # S3 buckets with versioning and encryption
│   └── alb/               # Application Load Balancer with SSL
├── gcp/                    # GCP modules
│   ├── vpc/               # VPC network with subnets and firewall rules
│   ├── gke/               # Google Kubernetes Engine cluster
│   ├── cloudsql/          # Cloud SQL instances
│   ├── gcs/               # Cloud Storage buckets
│   └── lb/                # Cloud Load Balancing
├── examples/               # Usage examples
│   ├── aws-complete/      # Complete AWS infrastructure
│   └── gcp-complete/      # Complete GCP infrastructure
└── tests/                  # Terratest examples
```

## 🚀 Quick Start

### AWS VPC Module

```hcl
module "vpc" {
  source = "git::https://github.com/YOUR_USERNAME/terraform-multicloud-modules.git//aws/vpc"

  name               = "production-vpc"
  cidr_block         = "10.0.0.0/16"
  availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]
  
  public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnet_cidrs = ["10.0.10.0/24", "10.0.11.0/24", "10.0.12.0/24"]
  
  enable_nat_gateway = true
  single_nat_gateway = false
  
  tags = {
    Environment = "production"
    ManagedBy   = "terraform"
  }
}
```

### GCP VPC Module

```hcl
module "vpc" {
  source = "git::https://github.com/YOUR_USERNAME/terraform-multicloud-modules.git//gcp/vpc"

  project_id   = "my-project-id"
  network_name = "production-vpc"
  
  subnets = [
    {
      subnet_name   = "subnet-01"
      subnet_ip     = "10.0.1.0/24"
      subnet_region = "us-central1"
    },
    {
      subnet_name   = "subnet-02"
      subnet_ip     = "10.0.2.0/24"
      subnet_region = "us-central1"
    }
  ]
  
  firewall_rules = [
    {
      name        = "allow-ssh"
      description = "Allow SSH from specific IPs"
      direction   = "INGRESS"
      ranges      = ["35.235.240.0/20"]
      allow = [{
        protocol = "tcp"
        ports    = ["22"]
      }]
    }
  ]
}
```

## 📚 Available Modules

### AWS Modules

| Module | Description | Documentation |
|--------|-------------|---------------|
| [vpc](aws/vpc) | VPC with public/private subnets, NAT gateway, route tables | [README](aws/vpc/README.md) |
| [eks](aws/eks) | Amazon EKS cluster with managed node groups | [README](aws/eks/README.md) |
| [rds](aws/rds) | RDS database instances with backup configuration | [README](aws/rds/README.md) |
| [s3](aws/s3) | S3 buckets with encryption and lifecycle policies | [README](aws/s3/README.md) |
| [alb](aws/alb) | Application Load Balancer with SSL termination | [README](aws/alb/README.md) |

### GCP Modules

| Module | Description | Documentation |
|--------|-------------|---------------|
| [vpc](gcp/vpc) | VPC network with subnets and firewall rules | [README](gcp/vpc/README.md) |
| [gke](gcp/gke) | Google Kubernetes Engine cluster with node pools | [README](gcp/gke/README.md) |
| [cloudsql](gcp/cloudsql) | Cloud SQL instances for PostgreSQL/MySQL | [README](gcp/cloudsql/README.md) |
| [gcs](gcp/gcs) | Cloud Storage buckets with lifecycle management | [README](gcp/gcs/README.md) |
| [lb](gcp/lb) | HTTP(S) Load Balancer with SSL | [README](gcp/lb/README.md) |

## 🛠️ Prerequisites

- [Terraform](https://www.terraform.io/downloads.html) >= 1.0
- AWS CLI configured (for AWS modules)
- gcloud CLI configured (for GCP modules)
- Appropriate cloud provider credentials

## 💡 Usage Examples

See the [examples](examples/) directory for complete infrastructure examples:

- **[AWS Complete Example](examples/aws-complete/)**: Full AWS infrastructure with VPC, EKS, RDS, and ALB
- **[GCP Complete Example](examples/gcp-complete/)**: Full GCP infrastructure with VPC, GKE, Cloud SQL, and Load Balancer

## 🔒 Security Best Practices

All modules implement security best practices:

- ✅ Encryption at rest and in transit
- ✅ Private subnets for databases and compute
- ✅ Security groups/firewall rules with least privilege
- ✅ IAM roles with minimal required permissions
- ✅ Automated backups and disaster recovery
- ✅ Logging and monitoring enabled by default

## 🧪 Testing

Modules are validated using:
- `terraform fmt` - Code formatting
- `terraform validate` - Syntax validation
- `tflint` - Linting for best practices
- `tfsec` - Security scanning
- GitHub Actions CI/CD pipeline

Run tests locally:

```bash
# Format check
terraform fmt -check -recursive

# Validate all modules
for dir in aws/* gcp/*; do
  cd $dir
  terraform init -backend=false
  terraform validate
  cd -
done

# Security scan
tfsec .
```

## 📖 Module Development Guidelines

When contributing or creating new modules:

1. **Variables**: Use clear, descriptive variable names with validation rules
2. **Outputs**: Export useful values for module composition
3. **Documentation**: Include comprehensive README with examples
4. **Defaults**: Provide sensible defaults for optional variables
5. **Security**: Follow cloud provider security best practices
6. **Testing**: Add example usage in `examples/` directory

## 🤝 Contributing

Contributions are welcome! Please:

1. Fork the repository
2. Create a feature branch
3. Add tests for new modules
4. Update documentation
5. Submit a pull request

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🔗 Resources

- [Terraform Best Practices](https://www.terraform-best-practices.com/)
- [AWS Well-Architected Framework](https://aws.amazon.com/architecture/well-architected/)
- [GCP Best Practices](https://cloud.google.com/architecture/framework)

## 📞 Support

For questions or issues, please open a GitHub issue or reach out via:
- GitHub Issues: [Create an issue](https://github.com/YOUR_USERNAME/terraform-multicloud-modules/issues)
- Discussions: [Start a discussion](https://github.com/YOUR_USERNAME/terraform-multicloud-modules/discussions)

---

**Made with ❤️ for the DevOps community**
