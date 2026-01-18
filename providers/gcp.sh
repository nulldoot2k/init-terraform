#!/bin/bash

# GCP Provider Configuration

# Load module templates
MODULES_SCRIPT="$SCRIPT_DIR/modules_templates/gcp_modules.sh"
if [ -f "$MODULES_SCRIPT" ]; then
    source "$MODULES_SCRIPT"
fi

# Module definitions
GCP_MODULES=(
    "network:VPC Network & Firewall"
    "compute:Compute Engine (VM)"
    "storage:Cloud Storage (Bucket)"
    "sql:Cloud SQL (Database)"
    "loadbalancer:Load Balancer"
    "kubernetes:Google Kubernetes Engine (GKE)"
    "cdn:Cloud CDN"
    "autoscaling:Instance Group Auto Scaling"
    "dns:Cloud DNS"
    "functions:Cloud Functions"
)

display_available_modules() {
    local idx=1
    for module in "${GCP_MODULES[@]}"; do
        local module_name="${module%%:*}"
        local module_desc="${module##*:}"
        echo "  $idx) $module_desc"
        ((idx++))
    done
}

validate_module_choice() {
    local choice=$1
    if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le ${#GCP_MODULES[@]} ]; then
        return 0
    fi
    return 1
}

get_module_name() {
    local choice=$1
    local idx=$((choice - 1))
    local module="${GCP_MODULES[$idx]}"
    echo "${module%%:*}"
}

generate_root_files() {
    cat > README.md << EOF
# $PROJECT_NAME

Terraform Infrastructure as Code - Google Cloud Platform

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

Setup GCP authentication:
\`\`\`bash
gcloud auth application-default login
# or
export GOOGLE_APPLICATION_CREDENTIALS="/path/to/key.json"
\`\`\`
EOF
}

generate_selected_modules() {
    local modules=("$@")
    
    for module in "${modules[@]}"; do
        case $module in
            network) create_network_module ;;
            compute) create_compute_module ;;
            storage) create_storage_module ;;
            sql) create_sql_module ;;
            loadbalancer) create_loadbalancer_module ;;
            kubernetes) create_kubernetes_module ;;
            cdn) create_cdn_module ;;
            autoscaling) create_autoscaling_module ;;
            dns) create_dns_module ;;
            functions) create_functions_module ;;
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
  backend "gcs" {
    bucket = "terraform-state-$PROJECT_NAME"
    prefix = "$ENV"
  }
}
EOF

        # Main
        cat > "$ENV_DIR/main.tf" << 'MAINEOF'
terraform {
  required_version = ">= 1.0"
  
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
MAINEOF

        # Add module blocks
        for module in "${modules[@]}"; do
            case $module in
                network)
                    cat >> "$ENV_DIR/main.tf" << 'NETEOF'

# Network Module
module "network" {
  source = "../../modules/network"
  
  name           = "${var.project_name}-${var.environment}"
  project_id     = var.project_id
  region         = var.region
  public_subnets = var.public_subnets
}
NETEOF
                    ;;
                compute)
                    cat >> "$ENV_DIR/main.tf" << 'COMPEOF'

# Compute Module
module "compute_web" {
  source = "../../modules/compute"
  
  name         = "${var.project_name}-${var.environment}-web"
  project_id   = var.project_id
  zone         = var.zone
  machine_type = var.machine_type
  subnetwork   = module.network.subnet_ids[0]
  
  tags   = ["web", "ssh"]
  labels = var.common_labels
  
  startup_script = <<-EOF
    #!/bin/bash
    apt-get update
    apt-get install -y nginx
  EOF
}
COMPEOF
                    ;;
                storage)
                    cat >> "$ENV_DIR/main.tf" << 'STOREOF'

# Storage Module
module "storage" {
  source = "../../modules/storage"
  
  bucket_name      = "${var.project_name}-${var.environment}-storage"
  project_id       = var.project_id
  location         = var.storage_location
  enable_versioning = var.storage_enable_versioning
  
  labels = var.common_labels
}
STOREOF
                    ;;
                sql)
                    cat >> "$ENV_DIR/main.tf" << 'SQLEOF'

# SQL Module
module "sql" {
  source = "../../modules/sql"
  
  name             = "${var.project_name}-${var.environment}-db"
  project_id       = var.project_id
  region           = var.region
  database_version = var.sql_database_version
  tier             = var.sql_tier
  
  database_name = var.sql_database_name
  user_name     = var.sql_user_name
  user_password = var.sql_user_password
}
SQLEOF
                    ;;
            esac
        done

        # Variables
        cat > "$ENV_DIR/variables.tf" << 'VAREOF'
variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "GCP region"
  type        = string
}

variable "zone" {
  description = "GCP zone"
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

variable "common_labels" {
  description = "Common resource labels"
  type        = map(string)
}
VAREOF

        # Add variables based on modules
        for module in "${modules[@]}"; do
            case $module in
                network)
                    cat >> "$ENV_DIR/variables.tf" << 'NETVAREOF'

# Network Variables
variable "public_subnets" {
  description = "Public subnets configuration"
  type = list(object({
    cidr = string
  }))
}
NETVAREOF
                    ;;
                compute)
                    cat >> "$ENV_DIR/variables.tf" << 'COMPVAREOF'

# Compute Variables
variable "machine_type" {
  description = "GCE machine type"
  type        = string
}
COMPVAREOF
                    ;;
                storage)
                    cat >> "$ENV_DIR/variables.tf" << 'STORVAREOF'

# Storage Variables
variable "storage_location" {
  description = "Storage location"
  type        = string
  default     = "ASIA-SOUTHEAST1"
}

variable "storage_enable_versioning" {
  description = "Enable storage versioning"
  type        = bool
  default     = false
}
STORVAREOF
                    ;;
                sql)
                    cat >> "$ENV_DIR/variables.tf" << 'SQLVAREOF'

# SQL Variables
variable "sql_database_version" {
  description = "SQL database version"
  type        = string
  default     = "MYSQL_8_0"
}

variable "sql_tier" {
  description = "SQL instance tier"
  type        = string
}

variable "sql_database_name" {
  description = "SQL database name"
  type        = string
}

variable "sql_user_name" {
  description = "SQL user name"
  type        = string
}

variable "sql_user_password" {
  description = "SQL user password"
  type        = string
  sensitive   = true
}
SQLVAREOF
                    ;;
            esac
        done

        # Outputs
        cat > "$ENV_DIR/outputs.tf" << 'OUTEOF'
# Outputs
OUTEOF

        for module in "${modules[@]}"; do
            case $module in
                network)
                    cat >> "$ENV_DIR/outputs.tf" << 'NETOUTEOF'

output "network_name" {
  description = "VPC network name"
  value       = module.network.network_name
}
NETOUTEOF
                    ;;
                compute)
                    cat >> "$ENV_DIR/outputs.tf" << 'COMPOUTEOF'

output "compute_public_ip" {
  description = "Compute instance public IP"
  value       = module.compute_web.public_ip
}
COMPOUTEOF
                    ;;
                storage)
                    cat >> "$ENV_DIR/outputs.tf" << 'STOROUTEOF'

output "storage_bucket_name" {
  description = "Storage bucket name"
  value       = module.storage.bucket_name
}
STOROUTEOF
                    ;;
                sql)
                    cat >> "$ENV_DIR/outputs.tf" << 'SQLOUTEOF'

output "sql_connection_name" {
  description = "SQL connection name"
  value       = module.sql.instance_connection_name
}

output "sql_public_ip" {
  description = "SQL public IP"
  value       = module.sql.public_ip
}
SQLOUTEOF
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
            MACHINE_TYPE="e2-micro"
            SQL_TIER="db-f1-micro"
            PUBLIC_CIDRS='[{ cidr = "10.0.1.0/24" }]'
            ;;
        staging)
            MACHINE_TYPE="e2-small"
            SQL_TIER="db-g1-small"
            PUBLIC_CIDRS='[{ cidr = "10.1.1.0/24" }]'
            ;;
        prod)
            MACHINE_TYPE="e2-medium"
            SQL_TIER="db-n1-standard-1"
            PUBLIC_CIDRS='[{ cidr = "10.2.1.0/24" }]'
            ;;
    esac
    
    cat > "environments/$ENV/terraform.tfvars.example" << EOF
project_id   = "your-gcp-project-id"
region       = "asia-southeast1"
zone         = "asia-southeast1-a"
project_name = "$PROJECT_NAME"
environment  = "$ENV"

common_labels = {
  project     = "$PROJECT_NAME"
  environment = "$ENV"
  managed_by  = "terraform"
}
EOF

    for module in "${modules[@]}"; do
        case $module in
            network)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Network Configuration
public_subnets = $PUBLIC_CIDRS
EOF
                ;;
            compute)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Compute Configuration
machine_type = "$MACHINE_TYPE"
EOF
                ;;
            storage)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Storage Configuration
storage_enable_versioning = false
EOF
                ;;
            sql)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# SQL Configuration
sql_tier           = "$SQL_TIER"
sql_database_name  = "myapp"
sql_user_name      = "admin"
sql_user_password  = "CHANGE_ME_PLEASE"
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

# Variables
*.tfvars
!*.tfvars.example

# GCP
*.json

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
