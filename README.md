# Terraform Project Initializer

Công cụ tự động khởi tạo dự án **Terraform** chuyên nghiệp, hỗ trợ đa cloud provider (BizFly Cloud, AWS, GCP) với cấu trúc workspace chuẩn (dev/staging/prod), modules tách biệt và best practices IaC.

[![Terraform Version](https://img.shields.io/badge/Terraform-%3E%3D%201.5-blue?logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform/downloads)
[![BizFly Cloud](https://img.shields.io/badge/BizFly%20Cloud-supported-success?logo=terraform&logoColor=white)](https://registry.terraform.io/providers/bizflycloud/bizflycloud/latest/docs)
[![AWS](https://img.shields.io/badge/AWS-supported-orange?logo=amazon-aws&logoColor=white)](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
[![GCP](https://img.shields.io/badge/GCP-supported-blue?logo=google-cloud&logoColor=white)](https://registry.terraform.io/providers/hashicorp/google/latest/docs)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

## Tính năng nổi bật

- **Hỗ trợ 3 provider**: BizFly Cloud (native), AWS, GCP
- **10 module phổ biến** mỗi provider (VPC/Network, Server/Compute, Storage, Database, Load Balancer, Kubernetes, CDN, Auto Scaling, DNS, Registry/Functions, ...)
- **Cấu trúc workspace chuyên nghiệp**:

  ```
  project-name/
  ├── environments/
  │   ├── dev/
  │   │   ├── main.tf
  │   │   ├── variables.tf
  │   │   ├── outputs.tf
  │   │   ├── backend.tf
  │   │   └── terraform.tfvars.example
  │   ├── staging/
  │   └── prod/
  ├── modules/
  │   ├── network/
  │   ├── compute/
  │   └── ... (mỗi module riêng biệt)
  ├── scripts/
  │   ├── validate.sh
  │   ├── plan.sh
  │   └── apply.sh
  ├── .gitignore
  └── README.md
  ```

- **Tự động generate** backend (S3/GCS), variables, outputs, tfvars.example theo môi trường
- **Hỗ trợ input linh hoạt**: chọn module bằng dấu cách hoặc dấu phẩy (1 2 3 hoặc 1,2,3)
- **Tạo project ở thư mục cha** (ngoài thư mục chứa script)

## Yêu cầu

- Bash (Linux/macOS hoặc WSL trên Windows)
- Terraform >= 1.5.0
- Đã cài provider CLI nếu cần (gcloud, aws cli, bizflycloud cli – tùy chọn)

## Cài đặt & Sử dụng

1. Clone repository

```bash
git clone https://github.com/your-username/terraform-initializer.git
cd terraform-initializer
```

2. Chạy script (từ thư mục chứa script)

```
chmod +x init-terraform-project.sh
./init-terraform-project.sh my-awesome-project
```

3. Theo hướng dẫn trên màn hình:
- Chọn provider (1: BizFly, 2: AWS, 3: GCP)
- Chọn modules (ví dụ: 1 3 5 6 hoặc 1,4,7,10)

4. Sau khi tạo xong, di chuyển vào project và bắt đầu

```
cd ../my-awesome-project/environments/dev

# Copy file mẫu và chỉnh sửa
cp terraform.tfvars.example terraform.tfvars

# Thiết lập credentials (ví dụ GCP)
gcloud auth application-default login

# Hoặc AWS
export AWS_ACCESS_KEY_ID=...
export AWS_SECRET_ACCESS_KEY=...

# Khởi tạo
terraform init

# Kiểm tra kế hoạch
terraform plan

# Áp dụng (cẩn thận!)
terraform apply
```

## Cấu trúc & Best Practices

- Environments: Tách biệt dev/staging/prod với backend riêng (S3 cho AWS/BizFly, GCS cho GCP)
- Modules: Mỗi module là một thư mục riêng, tái sử dụng được
- Variables: Định nghĩa rõ ràng, có default hợp lý, sensitive cho password/key
- Outputs: Export các giá trị quan trọng (IP, endpoint, ARN, ...)
- Scripts tiện ích:
  - scripts/validate.sh → kiểm tra fmt + validate tất cả environments
  - scripts/plan.sh dev → plan cho môi trường dev
  - scripts/apply.sh prod → apply plan đã tạo

## Supported Providers & Modules

```
| #  | BizFly Cloud                  | AWS                              | GCP                              |
|----|-------------------------------|----------------------------------|----------------------------------|
| 1  | VPC Network & Firewall        | VPC                              | VPC Network & Firewall           |
| 2  | Cloud Server                  | EC2                              | Compute Engine                   |
| 3  | Block Storage (Volume)        | S3                               | Cloud Storage (Bucket)           |
| 4  | Cloud Database                | RDS                              | Cloud SQL                        |
| 5  | Load Balancer                 | Elastic Load Balancing (ALB/NLB) | Load Balancer                    |
| 6  | Kubernetes (K8S)              | EKS                              | Google Kubernetes Engine (GKE)   |
| 7  | CDN (Content Delivery)        | CloudFront                       | Cloud CDN                        |
| 8  | Auto Scaling                  | Auto Scaling Group               | Instance Group Auto Scaling      |
| 9  | Cloud DNS                     | Route 53                         | Cloud DNS                        |
| 10 | Container Registry            | ECR                              | Cloud Functions / Artifact Registry |
```

## Cấu hình Credentials

BizFly Cloud
```
export BIZFLYCLOUD_EMAIL=...
export BIZFLYCLOUD_PASSWORD=...
export BIZFLYCLOUD_REGION=HN
```

AWS
```
aws configure
# hoặc export AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY
```

GCP
```
gcloud auth application-default login
# hoặc export GOOGLE_APPLICATION_CREDENTIALS=...
```

