#!/bin/bash

# AWS Module Templates - Full version for 4 modules: vpc, ec2, s3, rds

create_vpc_module() {
    local MODULE_DIR="modules/vpc"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(var.tags, { Name = "${var.name}-vpc" })
}

resource "aws_subnet" "public" {
  count                   = length(var.public_subnet_cidrs)
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = true

  tags = merge(var.tags, { Name = "${var.name}-public-subnet-${count.index + 1}" })
}

resource "aws_subnet" "private" {
  count             = length(var.private_subnet_cidrs)
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]

  tags = merge(var.tags, { Name = "${var.name}-private-subnet-${count.index + 1}" })
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = merge(var.tags, { Name = "${var.name}-igw" })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = merge(var.tags, { Name = "${var.name}-public-rt" })
}

resource "aws_route_table_association" "public" {
  count          = length(aws_subnet.public)
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_eip" "nat" {
  count  = var.enable_nat_gateway ? 1 : 0
  domain = "vpc"
  tags   = merge(var.tags, { Name = "${var.name}-nat-eip" })
}

resource "aws_nat_gateway" "main" {
  count         = var.enable_nat_gateway ? 1 : 0
  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public[0].id
  tags          = merge(var.tags, { Name = "${var.name}-nat" })
  depends_on    = [aws_internet_gateway.main]
}

resource "aws_route_table" "private" {
  count  = var.enable_nat_gateway ? 1 : 0
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main[0].id
  }

  tags = merge(var.tags, { Name = "${var.name}-private-rt" })
}

resource "aws_route_table_association" "private" {
  count          = var.enable_nat_gateway ? length(aws_subnet.private) : 0
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[0].id
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "vpc_cidr" { type = string }
variable "availability_zones" { type = list(string) }
variable "public_subnet_cidrs" { type = list(string) }
variable "private_subnet_cidrs" { type = list(string) default = [] }
variable "enable_nat_gateway" { type = bool default = false }
variable "tags" { type = map(string) default = {} }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "vpc_id" { value = aws_vpc.main.id }
output "public_subnet_ids" { value = aws_subnet.public[*].id }
output "private_subnet_ids" { value = aws_subnet.private[*].id }
EOF
}

create_ec2_module() {
    local MODULE_DIR="modules/ec2"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "aws_security_group" "this" {
  name        = "${var.name}-sg"
  vpc_id      = var.vpc_id
  description = "Security group for EC2 ${var.name}"

  dynamic "ingress" {
    for_each = var.ingress_rules
    content {
      from_port   = ingress.value.from_port
      to_port     = ingress.value.to_port
      protocol    = ingress.value.protocol
      cidr_blocks = ingress.value.cidr_blocks
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.name}-sg" })
}

resource "aws_instance" "this" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.this.id]
  key_name               = var.key_name

  root_block_device {
    volume_size = var.root_volume_size
    volume_type = var.root_volume_type
  }

  user_data = var.user_data

  tags = merge(var.tags, { Name = var.name })
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "ami_id" { type = string }
variable "instance_type" { type = string default = "t3.micro" }
variable "vpc_id" { type = string }
variable "subnet_id" { type = string }
variable "key_name" { type = string default = "" }
variable "ingress_rules" { type = list(map(any)) default = [] }
variable "root_volume_size" { type = number default = 20 }
variable "root_volume_type" { type = string default = "gp3" }
variable "user_data" { type = string default = "" }
variable "tags" { type = map(string) default = {} }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "instance_id" { value = aws_instance.this.id }
output "public_ip"   { value = aws_instance.this.public_ip }
output "private_ip"  { value = aws_instance.this.private_ip }
EOF
}

create_s3_module() {
    local MODULE_DIR="modules/s3"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "aws_s3_bucket" "this" {
  bucket        = var.bucket_name
  force_destroy = var.force_destroy

  tags = merge(var.tags, { Name = var.bucket_name })
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id
  versioning_configuration {
    status = var.enable_versioning ? "Enabled" : "Suspended"
  }
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket                  = aws_s3_bucket.this.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "bucket_name" { type = string }
variable "enable_versioning" { type = bool default = false }
variable "force_destroy" { type = bool default = false }
variable "tags" { type = map(string) default = {} }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "bucket_id"          { value = aws_s3_bucket.this.id }
output "bucket_arn"         { value = aws_s3_bucket.this.arn }
output "bucket_domain_name" { value = aws_s3_bucket.this.bucket_domain_name }
EOF
}

create_rds_module() {
    local MODULE_DIR="modules/rds"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-subnet-group"
  subnet_ids = var.subnet_ids

  tags = merge(var.tags, { Name = "${var.name}-subnet-group" })
}

resource "aws_security_group" "rds_sg" {
  name   = "${var.name}-sg"
  vpc_id = var.vpc_id

  ingress {
    from_port   = var.port
    to_port     = var.port
    protocol    = "tcp"
    cidr_blocks = var.allowed_cidr_blocks
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.name}-sg" })
}

resource "aws_db_instance" "this" {
  identifier             = var.name
  engine                 = var.engine
  engine_version         = var.engine_version
  instance_class         = var.instance_class
  allocated_storage      = var.allocated_storage
  storage_type           = var.storage_type
  storage_encrypted      = var.storage_encrypted
  db_name                = var.database_name
  username               = var.master_username
  password               = var.master_password
  port                   = var.port

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.rds_sg.id]

  backup_retention_period = var.backup_retention_period
  multi_az                = var.multi_az
  publicly_accessible     = false
  skip_final_snapshot     = var.skip_final_snapshot
  deletion_protection     = var.deletion_protection

  tags = merge(var.tags, { Name = var.name })
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "vpc_id" { type = string }
variable "subnet_ids" { type = list(string) }
variable "engine" { type = string default = "mysql" }
variable "engine_version" { type = string default = "8.0" }
variable "instance_class" { type = string default = "db.t3.micro" }
variable "allocated_storage" { type = number default = 20 }
variable "storage_type" { type = string default = "gp3" }
variable "storage_encrypted" { type = bool default = true }
variable "database_name" { type = string }
variable "master_username" { type = string }
variable "master_password" { type = string sensitive = true }
variable "port" { type = number default = 3306 }
variable "allowed_cidr_blocks" { type = list(string) default = ["10.0.0.0/16"] }
variable "backup_retention_period" { type = number default = 7 }
variable "multi_az" { type = bool default = false }
variable "skip_final_snapshot" { type = bool default = true }
variable "deletion_protection" { type = bool default = true }
variable "tags" { type = map(string) default = {} }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "db_instance_id"      { value = aws_db_instance.this.id }
output "db_instance_endpoint" { value = aws_db_instance.this.endpoint }
output "db_instance_address"  { value = aws_db_instance.this.address }
EOF
}

create_elb_module() {
    local MODULE_DIR="modules/elb"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "aws_lb" "this" {
  name               = "${var.name}-alb"
  internal           = var.internal
  load_balancer_type = "application"
  security_groups    = var.security_groups
  subnets            = var.subnet_ids

  tags = merge(var.tags, { Name = "${var.name}-alb" })
}

resource "aws_lb_target_group" "this" {
  name     = "${var.name}-tg"
  port     = var.target_port
  protocol = var.target_protocol
  vpc_id   = var.vpc_id
  target_type = "instance"

  health_check {
    enabled = true
    path    = var.health_check_path
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "internal" { type = bool default = false }
variable "security_groups" { type = list(string) }
variable "subnet_ids" { type = list(string) }
variable "vpc_id" { type = string }
variable "target_port" { type = number default = 80 }
variable "target_protocol" { type = string default = "HTTP" }
variable "health_check_path" { type = string default = "/" }
variable "tags" { type = map(string) default = {} }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "alb_dns_name" { value = aws_lb.this.dns_name }
output "target_group_arn" { value = aws_lb_target_group.this.arn }
EOF
}

create_eks_module() {
    local MODULE_DIR="modules/eks"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = "${var.name}-eks"
  cluster_version = var.cluster_version
  vpc_id          = var.vpc_id
  subnet_ids      = var.subnet_ids

  eks_managed_node_groups = {
    default = {
      min_size     = var.min_size
      max_size     = var.max_size
      desired_size = var.desired_size
      instance_types = ["t3.medium"]
    }
  }
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "cluster_version" { type = string default = "1.30" }
variable "vpc_id" { type = string }
variable "subnet_ids" { type = list(string) }
variable "min_size" { type = number default = 1 }
variable "max_size" { type = number default = 5 }
variable "desired_size" { type = number default = 2 }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "cluster_endpoint" { value = module.eks.cluster_endpoint }
output "cluster_name" { value = module.eks.cluster_name }
EOF
}

create_autoscaling_module() {
    local MODULE_DIR="modules/autoscaling"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "aws_launch_template" "this" {
  name_prefix   = "${var.name}-"
  image_id      = var.ami_id
  instance_type = var.instance_type

  network_interfaces {
    associate_public_ip_address = true
  }
}

resource "aws_autoscaling_group" "this" {
  name                = "${var.name}-asg"
  min_size            = var.min_size
  max_size            = var.max_size
  desired_capacity    = var.desired_capacity
  vpc_zone_identifier = var.subnet_ids

  launch_template {
    id      = aws_launch_template.this.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = var.name
    propagate_at_launch = true
  }
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "ami_id" { type = string }
variable "instance_type" { type = string default = "t3.micro" }
variable "min_size" { type = number default = 1 }
variable "max_size" { type = number default = 5 }
variable "desired_capacity" { type = number default = 2 }
variable "subnet_ids" { type = list(string) }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "asg_name" { value = aws_autoscaling_group.this.name }
EOF
}

create_cloudfront_module() {
    local MODULE_DIR="modules/cloudfront"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "aws_cloudfront_distribution" "this" {
  origin {
    domain_name = var.origin_domain
    origin_id   = "origin-${var.name}"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = "index.html"

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "origin-${var.name}"

    forwarded_values {
      query_string = false
      cookies { forward = "none" }
    }

    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 3600
    max_ttl                = 86400
  }

  restrictions {
    geo_restriction { restriction_type = "none" }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "origin_domain" { type = string }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "distribution_id" { value = aws_cloudfront_distribution.this.id }
output "domain_name" { value = aws_cloudfront_distribution.this.domain_name }
EOF
}

create_iam_module() {
    local MODULE_DIR="modules/iam"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "aws_iam_role" "this" {
  name = "${var.name}-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = var.service }
    }]
  })
}

resource "aws_iam_role_policy" "this" {
  name   = "${var.name}-policy"
  role   = aws_iam_role.this.id
  policy = var.policy_document
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "service" { type = string default = "ec2.amazonaws.com" }
variable "policy_document" { type = string }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "role_arn" { value = aws_iam_role.this.arn }
EOF
}

create_dynamodb_module() {
    local MODULE_DIR="modules/dynamodb"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "aws_dynamodb_table" "this" {
  name           = var.table_name
  billing_mode   = "PAY_PER_REQUEST"
  hash_key       = var.hash_key

  attribute {
    name = var.hash_key
    type = "S"
  }

  tags = merge(var.tags, { Name = var.table_name })
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "table_name" { type = string }
variable "hash_key" { type = string default = "id" }
variable "tags" { type = map(string) default = {} }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "table_arn" { value = aws_dynamodb_table.this.arn }
EOF
}
