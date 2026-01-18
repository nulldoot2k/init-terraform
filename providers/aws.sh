#!/bin/bash

# AWS Provider Configuration

# Load module templates
MODULES_SCRIPT="$SCRIPT_DIR/modules_templates/aws_modules.sh"
if [ -f "$MODULES_SCRIPT" ]; then
    source "$MODULES_SCRIPT"
fi

# Module definitions
AWS_MODULES=(
    "vpc:VPC (Virtual Private Cloud)"
    "ec2:EC2 (Elastic Compute)"
    "s3:S3 (Object Storage)"
    "rds:RDS (Relational Database)"
    "elb:Elastic Load Balancing (ALB/NLB)"
    "eks:EKS (Kubernetes)"
    "autoscaling:Auto Scaling Group"
    "cloudfront:CloudFront (CDN)"
    "iam:IAM (Identity & Access)"
    "dynamodb:DynamoDB (NoSQL)"
)

display_available_modules() {
    local idx=1
    for module in "${AWS_MODULES[@]}"; do
        local module_name="${module%%:*}"
        local module_desc="${module##*:}"
        echo "  $idx) $module_desc"
        ((idx++))
    done
}

validate_module_choice() {
    local choice=$1
    if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le ${#AWS_MODULES[@]} ]; then
        return 0
    fi
    return 1
}

get_module_name() {
    local choice=$1
    local idx=$((choice - 1))
    local module="${AWS_MODULES[$idx]}"
    echo "${module%%:*}"
}

generate_root_files() {
    cat > README.md << EOF
# $PROJECT_NAME

Terraform Infrastructure as Code - AWS

## 📦 Modules

Modules được tạo:
$(for module in "${SELECTED_MODULES[@]}"; do echo "- $module"; done)

## 🚀 Quick Start

\`\`\`bash
# Development
cd environments/dev
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform plan
terraform apply
\`\`\`

## 🔐 Security

Configure AWS credentials:
\`\`\`bash
aws configure
# or
export AWS_ACCESS_KEY_ID="your-key"
export AWS_SECRET_ACCESS_KEY="your-secret"
\`\`\`
EOF
}

generate_selected_modules() {
    local modules=("$@")
    
    for module in "${modules[@]}"; do
        case $module in
            vpc) create_vpc_module ;;
            ec2) create_ec2_module ;;
            s3) create_s3_module ;;
            rds) create_rds_module ;;
            elb) create_elb_module ;;
            eks) create_eks_module ;;
            autoscaling) create_autoscaling_module ;;
            cloudfront) create_cloudfront_module ;;
            iam) create_iam_module ;;
            dynamodb) create_dynamodb_module ;;
        esac
    done
}

generate_environments() {
    local modules=("$@")
    
    for ENV in dev staging prod; do
        ENV_DIR="environments/$ENV"
        
        # Backend
        cat > "$ENV_DIR/backend.tf" << EOF
terraform {
  backend "s3" {
    bucket         = "terraform-state-$PROJECT_NAME"
    key            = "$ENV/terraform.tfstate"
    region         = "ap-southeast-1"
    encrypt        = true
    # dynamodb_table = "terraform-lock-$PROJECT_NAME"
  }
}
EOF

        # Main - Generate based on selected modules
        cat > "$ENV_DIR/main.tf" << 'MAINEOF'
terraform {
  required_version = ">= 1.0"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
  
  default_tags {
    tags = var.common_tags
  }
}
MAINEOF

        # Add module blocks based on selection
        for module in "${modules[@]}"; do
            case $module in
                vpc)
                    cat >> "$ENV_DIR/main.tf" << 'VPCEOF'

# VPC Module
module "vpc" {
  source = "../../modules/vpc"
  
  name                 = "${var.project_name}-${var.environment}"
  vpc_cidr             = var.vpc_cidr
  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  enable_nat_gateway   = var.enable_nat_gateway
  
  tags = var.common_tags
}
VPCEOF
                    ;;
                ec2)
                    cat >> "$ENV_DIR/main.tf" << 'EC2EOF'

# EC2 Module
module "ec2_web" {
  source = "../../modules/ec2"
  
  name          = "${var.project_name}-${var.environment}-web"
  instance_type = var.ec2_instance_type
  vpc_id        = module.vpc.vpc_id
  subnet_id     = module.vpc.public_subnet_ids[0]
  key_name      = var.ec2_key_name
  
  ingress_rules = [
    {
      from_port   = 80
      to_port     = 80
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    },
    {
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    },
    {
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]
  
  tags = var.common_tags
}
EC2EOF
                    ;;
                s3)
                    cat >> "$ENV_DIR/main.tf" << 'S3EOF'

# S3 Module
module "s3_storage" {
  source = "../../modules/s3"
  
  bucket_name        = "${var.project_name}-${var.environment}-storage"
  enable_versioning  = var.s3_enable_versioning
  block_public_access = true
  
  tags = var.common_tags
}
S3EOF
                    ;;
                rds)
                    cat >> "$ENV_DIR/main.tf" << 'RDSEOF'

# RDS Module
module "rds_database" {
  source = "../../modules/rds"
  
  name       = "${var.project_name}-${var.environment}-db"
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnet_ids
  
  engine         = var.rds_engine
  engine_version = var.rds_engine_version
  instance_class = var.rds_instance_class
  
  database_name   = var.rds_database_name
  master_username = var.rds_master_username
  master_password = var.rds_master_password
  
  allowed_cidr_blocks = [var.vpc_cidr]
  multi_az            = var.rds_multi_az
  
  tags = var.common_tags
}
RDSEOF
                    ;;
            esac
        done

        # Variables - Generate based on selected modules
        cat > "$ENV_DIR/variables.tf" << 'VAREOF'
variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "project_name" {
  description = "Project name"
  type        = string
}

variable "environment" {
  description = "Environment (dev/staging/prod)"
  type        = string
}

variable "common_tags" {
  description = "Common resource tags"
  type        = map(string)
}
VAREOF

        # Add variables based on selected modules
        for module in "${modules[@]}"; do
            case $module in
                vpc)
                    cat >> "$ENV_DIR/variables.tf" << 'VPCVAREOF'

# VPC Variables
variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
}

variable "availability_zones" {
  description = "List of availability zones"
  type        = list(string)
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDR blocks"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "Private subnet CIDR blocks"
  type        = list(string)
}

variable "enable_nat_gateway" {
  description = "Enable NAT Gateway"
  type        = bool
  default     = false
}
VPCVAREOF
                    ;;
                ec2)
                    cat >> "$ENV_DIR/variables.tf" << 'EC2VAREOF'

# EC2 Variables
variable "ec2_instance_type" {
  description = "EC2 instance type"
  type        = string
}

variable "ec2_key_name" {
  description = "EC2 SSH key name"
  type        = string
  default     = ""
}
EC2VAREOF
                    ;;
                s3)
                    cat >> "$ENV_DIR/variables.tf" << 'S3VAREOF'

# S3 Variables
variable "s3_enable_versioning" {
  description = "Enable S3 versioning"
  type        = bool
  default     = false
}
S3VAREOF
                    ;;
                rds)
                    cat >> "$ENV_DIR/variables.tf" << 'RDSVAREOF'

# RDS Variables
variable "rds_engine" {
  description = "RDS engine"
  type        = string
  default     = "mysql"
}

variable "rds_engine_version" {
  description = "RDS engine version"
  type        = string
  default     = "8.0"
}

variable "rds_instance_class" {
  description = "RDS instance class"
  type        = string
}

variable "rds_database_name" {
  description = "Database name"
  type        = string
}

variable "rds_master_username" {
  description = "Master username"
  type        = string
}

variable "rds_master_password" {
  description = "Master password"
  type        = string
  sensitive   = true
}

variable "rds_multi_az" {
  description = "Enable Multi-AZ"
  type        = bool
  default     = false
}
RDSVAREOF
                    ;;
            esac
        done

        # Outputs
        cat > "$ENV_DIR/outputs.tf" << 'OUTEOF'
# Outputs
OUTEOF

        for module in "${modules[@]}"; do
            case $module in
                vpc)
                    cat >> "$ENV_DIR/outputs.tf" << 'VPCOUTEOF'

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "Public subnet IDs"
  value       = module.vpc.public_subnet_ids
}
VPCOUTEOF
                    ;;
                ec2)
                    cat >> "$ENV_DIR/outputs.tf" << 'EC2OUTEOF'

output "ec2_instance_id" {
  description = "EC2 instance ID"
  value       = module.ec2_web.instance_id
}

output "ec2_public_ip" {
  description = "EC2 public IP"
  value       = module.ec2_web.public_ip
}
EC2OUTEOF
                    ;;
                s3)
                    cat >> "$ENV_DIR/outputs.tf" << 'S3OUTEOF'

output "s3_bucket_id" {
  description = "S3 bucket ID"
  value       = module.s3_storage.bucket_id
}

output "s3_bucket_arn" {
  description = "S3 bucket ARN"
  value       = module.s3_storage.bucket_arn
}
S3OUTEOF
                    ;;
                rds)
                    cat >> "$ENV_DIR/outputs.tf" << 'RDSOUTEOF'

output "rds_endpoint" {
  description = "RDS endpoint"
  value       = module.rds_database.db_instance_endpoint
}

output "rds_address" {
  description = "RDS address"
  value       = module.rds_database.db_instance_address
}
RDSOUTEOF
                    ;;
            esac
        done

        # tfvars example
        generate_tfvars_example "$ENV" "${modules[@]}"
    done
}

generate_tfvars_example() {
    local ENV=$1
    shift
    local modules=("$@")
    
    case $ENV in
        dev)
            EC2_TYPE="t3.micro"
            RDS_CLASS="db.t3.micro"
            VPC_CIDR="10.0.0.0/16"
            PUBLIC_CIDRS='["10.0.1.0/24", "10.0.2.0/24"]'
            PRIVATE_CIDRS='["10.0.11.0/24", "10.0.12.0/24"]'
            ;;
        staging)
            EC2_TYPE="t3.small"
            RDS_CLASS="db.t3.small"
            VPC_CIDR="10.1.0.0/16"
            PUBLIC_CIDRS='["10.1.1.0/24", "10.1.2.0/24"]'
            PRIVATE_CIDRS='["10.1.11.0/24", "10.1.12.0/24"]'
            ;;
        prod)
            EC2_TYPE="t3.medium"
            RDS_CLASS="db.t3.medium"
            VPC_CIDR="10.2.0.0/16"
            PUBLIC_CIDRS='["10.2.1.0/24", "10.2.2.0/24"]'
            PRIVATE_CIDRS='["10.2.11.0/24", "10.2.12.0/24"]'
            ;;
    esac
    
    cat > "environments/$ENV/terraform.tfvars.example" << EOF
aws_region   = "ap-southeast-1"
project_name = "$PROJECT_NAME"
environment  = "$ENV"

common_tags = {
  Project     = "$PROJECT_NAME"
  Environment = "$ENV"
  ManagedBy   = "Terraform"
}
EOF

    for module in "${modules[@]}"; do
        case $module in
            vpc)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# VPC Configuration
vpc_cidr             = "$VPC_CIDR"
availability_zones   = ["ap-southeast-1a", "ap-southeast-1b"]
public_subnet_cidrs  = $PUBLIC_CIDRS
private_subnet_cidrs = $PRIVATE_CIDRS
enable_nat_gateway   = false
EOF
                ;;
            ec2)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# EC2 Configuration
ec2_instance_type = "$EC2_TYPE"
ec2_key_name      = ""  # Add your SSH key name
EOF
                ;;
            s3)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# S3 Configuration
s3_enable_versioning = false
EOF
                ;;
            rds)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# RDS Configuration
rds_engine          = "mysql"
rds_engine_version  = "8.0"
rds_instance_class  = "$RDS_CLASS"
rds_database_name   = "myapp"
rds_master_username = "admin"
rds_master_password = "CHANGE_ME_PLEASE"  # Change this!
rds_multi_az        = false
EOF
                ;;
        esac
    done
}

generate_gitignore() {
    cat > .gitignore << 'EOF'
# Terraform
.terraform/
.terraform.lock.hcl
*.tfstate
*.tfstate.*
*.tfplan
*.tfplan.*

# Variables
*.tfvars
!*.tfvars.example

# IDE
.idea/
.vscode/

# OS
.DS_Store
EOF
}

generate_scripts() {
    cat > scripts/validate.sh << 'EOF'
#!/bin/bash
set -e

for env in dev staging prod; do
    echo "=== $env ==="
    cd "environments/$env"
    terraform fmt -check -diff || true
    terraform validate || true
    cd ../..
done
EOF
    chmod +x scripts/validate.sh

    cat > scripts/plan.sh << 'EOF'
#!/bin/bash
set -e
ENV=${1:-dev}
cd "environments/$ENV"
terraform plan -out=tfplan
EOF
    chmod +x scripts/plan.sh

    cat > scripts/apply.sh << 'EOF'
#!/bin/bash
set -e
ENV=${1:-dev}
cd "environments/$ENV"
terraform apply ${2:-tfplan}
EOF
    chmod +x scripts/apply.sh
}
