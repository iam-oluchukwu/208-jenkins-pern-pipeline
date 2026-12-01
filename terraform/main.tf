terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0, < 7.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  tiers = toset(["database", "api", "web"])
}

resource "aws_ecr_repository" "pern" {
  for_each             = local.tiers
  name                 = "pern-${each.key}"
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_security_group" "tier" {
  for_each    = local.tiers
  vpc_id      = var.vpc_id
  description = "PERN ${each.key} worker"

  egress {
    description = "Updates and container registry access"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  for_each          = local.tiers
  security_group_id = aws_security_group.tier[each.key].id
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = var.controller_cidr
}

resource "aws_vpc_security_group_ingress_rule" "web" {
  security_group_id = aws_security_group.tier["web"].id
  ip_protocol       = "tcp"
  from_port         = 3000
  to_port           = 3000
  cidr_ipv4         = var.demo_client_cidr
}

resource "aws_vpc_security_group_ingress_rule" "api" {
  security_group_id            = aws_security_group.tier["api"].id
  referenced_security_group_id = aws_security_group.tier["web"].id
  ip_protocol                  = "tcp"
  from_port                    = 5000
  to_port                      = 5000
}

resource "aws_vpc_security_group_ingress_rule" "database" {
  security_group_id            = aws_security_group.tier["database"].id
  referenced_security_group_id = aws_security_group.tier["api"].id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_instance" "tier" {
  for_each                    = local.tiers
  ami                         = data.aws_ssm_parameter.al2023.value
  instance_type               = "t3.micro"
  subnet_id                   = var.public_subnet_id
  key_name                    = var.key_name
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.tier[each.key].id]

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }

  tags = {
    Name    = "pern-${each.key}"
    Project = "pern-lab"
    Tier    = each.key
  }
}

output "web_url" {
  value = "http://${aws_instance.tier["web"].public_ip}:3000"
}

output "repositories" {
  value = { for tier, repo in aws_ecr_repository.pern : tier => repo.repository_url }
}
