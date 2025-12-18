# AWS VPC Module

This module creates a production-ready VPC on AWS with public and private subnets across multiple availability zones, NAT gateways for private subnet internet access, and VPC Flow Logs for network monitoring.

## Features

- ✅ Multi-AZ deployment for high availability
- ✅ Public subnets with Internet Gateway
- ✅ Private subnets with NAT Gateway
- ✅ VPC Flow Logs to CloudWatch
- ✅ Configurable NAT Gateway deployment (single or per-AZ)
- ✅ Automatic route table configuration
- ✅ DNS support enabled by default

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                          VPC                             │
│                    (e.g., 10.0.0.0/16)                  │
│                                                          │
│  ┌──────────────────┐       ┌──────────────────┐       │
│  │  Availability     │       │  Availability     │       │
│  │  Zone A          │       │  Zone B          │       │
│  │                  │       │                  │       │
│  │ ┌──────────────┐ │       │ ┌──────────────┐ │       │
│  │ │Public Subnet │ │       │ │Public Subnet │ │       │
│  │ │  10.0.1.0/24 │ │       │ │  10.0.2.0/24 │ │       │
│  │ │              │ │       │ │              │ │       │
│  │ │  NAT Gateway │ │       │ │  NAT Gateway │ │       │
│  │ └──────────────┘ │       │ └──────────────┘ │       │
│  │        ↕         │       │        ↕         │       │
│  │ ┌──────────────┐ │       │ ┌──────────────┐ │       │
│  │ │Private Subnet│ │       │ │Private Subnet│ │       │
│  │ │ 10.0.10.0/24 │ │       │ │ 10.0.11.0/24 │ │       │
│  │ └──────────────┘ │       │ └──────────────┘ │       │
│  └──────────────────┘       └──────────────────┘       │
│          ↕                           ↕                  │
│    Internet Gateway                                     │
└─────────────────────────────────────────────────────────┘
```

## Usage

### Basic Example

```hcl
module "vpc" {
  source = "../../aws/vpc"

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

### Cost-Optimized Example (Single NAT Gateway)

```hcl
module "vpc" {
  source = "../../aws/vpc"

  name               = "dev-vpc"
  cidr_block         = "10.0.0.0/16"
  availability_zones = ["us-east-1a", "us-east-1b"]
  
  public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
  private_subnet_cidrs = ["10.0.10.0/24", "10.0.11.0/24"]
  
  enable_nat_gateway = true
  single_nat_gateway = true  # Use single NAT Gateway to save costs
  
  tags = {
    Environment = "development"
  }
}
```

## Requirements

| Name | Version |
|------|---------|
| terraform | >= 1.0 |
| aws | ~> 5.0 |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| name | Name of the VPC | `string` | n/a | yes |
| cidr_block | CIDR block for the VPC | `string` | n/a | yes |
| availability_zones | List of availability zones | `list(string)` | n/a | yes |
| public_subnet_cidrs | CIDR blocks for public subnets | `list(string)` | n/a | yes |
| private_subnet_cidrs | CIDR blocks for private subnets | `list(string)` | n/a | yes |
| enable_nat_gateway | Enable NAT Gateway | `bool` | `true` | no |
| single_nat_gateway | Use single NAT Gateway for all AZs | `bool` | `false` | no |
| enable_dns_hostnames | Enable DNS hostnames | `bool` | `true` | no |
| enable_dns_support | Enable DNS support | `bool` | `true` | no |
| enable_flow_logs | Enable VPC Flow Logs | `bool` | `true` | no |
| flow_logs_retention_days | Flow Logs retention in days | `number` | `7` | no |
| tags | Additional tags | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| vpc_id | The ID of the VPC |
| vpc_cidr_block | The CIDR block of the VPC |
| public_subnet_ids | List of public subnet IDs |
| private_subnet_ids | List of private subnet IDs |
| nat_gateway_ids | List of NAT Gateway IDs |
| internet_gateway_id | ID of the Internet Gateway |
| public_route_table_id | ID of the public route table |
| private_route_table_ids | List of private route table IDs |

## Best Practices

1. **High Availability**: Deploy across at least 3 availability zones in production
2. **Cost Optimization**: Use `single_nat_gateway = true` for non-production environments
3. **CIDR Planning**: Choose CIDR blocks that don't overlap with other VPCs or on-premises networks
4. **Flow Logs**: Keep enabled for security auditing and troubleshooting
5. **Tagging**: Use consistent tagging strategy for cost allocation and resource management

## Security Considerations

- VPC Flow Logs are enabled by default for network monitoring
- NAT Gateways provide secure outbound internet access for private subnets
- No default security groups or NACLs are created (add separately)
- DNS support enabled for service discovery

## Cost Estimation

Approximate monthly costs (us-east-1):
- **NAT Gateway**: ~$32/month per NAT Gateway + data transfer costs
- **VPC Flow Logs**: ~$0.50/GB ingested to CloudWatch
- **Elastic IPs**: Free when attached to running NAT Gateways

**Cost Optimization Tips:**
- Use single NAT Gateway for dev/test environments
- Consider VPC endpoints for AWS services to avoid NAT Gateway data transfer charges
- Adjust Flow Logs retention period based on compliance requirements

## Examples

See the [examples](../../examples/aws-complete) directory for complete infrastructure setup.

## License

MIT License - see LICENSE file for details.
