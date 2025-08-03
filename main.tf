# Generate SSH key pair
resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Save private key locally
resource "local_file" "pem_file" {
  content         = tls_private_key.ssh.private_key_pem
  filename        = "${path.module}/nas_lab_key.pem"
  file_permission = "0400"
}

# Create AWS key pair from generated key
resource "aws_key_pair" "generated" {
  key_name   = "nas_lab_key_${terraform.workspace}"
  public_key = tls_private_key.ssh.public_key_openssh

  tags = {
    Name        = "NAS Lab Key"
    Environment = terraform.workspace
  }
}

# VPC
resource "aws_vpc" "main" {
  cidr_block           = "10.2.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "NAS Lab VPC"
  }
}

# Internet Gateway
resource "aws_internet_gateway" "gw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "NAS Lab IGW"
  }
}

# Public Subnet
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.2.1.0/24"
  map_public_ip_on_launch = true
  availability_zone       = data.aws_availability_zones.available.names[0]

  tags = {
    Name = "NAS Lab Public Subnet"
    Type = "Public"
  }
}

# Get available AZs
data "aws_availability_zones" "available" {
  state = "available"
}

# Route Table
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.gw.id
  }

  tags = {
    Name = "NAS Lab Public Route Table"
  }
}

# Route Table Association
resource "aws_route_table_association" "public_assoc" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# Security Group for SSH
resource "aws_security_group" "ssh_access" {
  name        = "nas_lab_ssh_access"
  description = "Allow SSH inbound traffic"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH from allowed IPs"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.allowed_ssh_ips
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "NAS Lab SSH Security Group"
  }
}

# Security Group for NAS services
resource "aws_security_group" "nas_services" {
  name        = "nas_lab_services"
  description = "Allow NAS services within VPC"
  vpc_id      = aws_vpc.main.id

  # NFS
  ingress {
    description = "NFS"
    from_port   = 2049
    to_port     = 2049
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }

  # SMB/CIFS
  ingress {
    description = "SMB/CIFS"
    from_port   = 445
    to_port     = 445
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }

  # iSCSI
  ingress {
    description = "iSCSI"
    from_port   = 3260
    to_port     = 3260
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }

  tags = {
    Name = "NAS Lab Services Security Group"
  }
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-*-${var.ubuntu_version}-${var.architecture}-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# NAS Instance
resource "aws_instance" "nas" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type              = var.instance_type
  subnet_id                  = aws_subnet.public.id
  key_name                   = aws_key_pair.generated.key_name
  associate_public_ip_address = true
  vpc_security_group_ids     = [
    aws_security_group.ssh_access.id,
    aws_security_group.nas_services.id
  ]

  # Root volume
  root_block_device {
    volume_size           = 20
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true

    tags = {
      Name = "NAS Root Volume"
    }
  }

  # HDD volumes for bulk storage (8x4TB)
  dynamic "ebs_block_device" {
    for_each = toset(["f", "g", "h", "i", "j", "k", "l", "m"])
    content {
      device_name           = "/dev/sd${ebs_block_device.value}"
      volume_type           = "sc1"
      volume_size           = 4000
      delete_on_termination = true
      encrypted             = true

      tags = {
        Name = "NAS HDD Volume ${upper(ebs_block_device.value)}"
        Type = "Bulk Storage"
      }
    }
  }

  # SSD volumes for cache/performance (6x240GB)
  dynamic "ebs_block_device" {
    for_each = toset(["n", "o", "p", "q", "r", "s"])
    content {
      device_name           = "/dev/sd${ebs_block_device.value}"
      volume_type           = "gp3"
      volume_size           = 240
      iops                  = 3000
      throughput            = 125
      delete_on_termination = true
      encrypted             = true

      tags = {
        Name = "NAS SSD Volume ${upper(ebs_block_device.value)}"
        Type = "Cache Storage"
      }
    }
  }

  # User data script for initial setup
  user_data = <<-EOF
    #!/bin/bash
    apt update
    apt upgrade -y
  EOF

  tags = {
    Name        = "NAS Server"
    Environment = terraform.workspace
    Type        = "Storage"
  }

  lifecycle {
    ignore_changes = [ami]
  }
}

# Client Instance
resource "aws_instance" "client" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type              = var.instance_type
  subnet_id                  = aws_subnet.public.id
  key_name                   = aws_key_pair.generated.key_name
  associate_public_ip_address = true
  vpc_security_group_ids     = [aws_security_group.ssh_access.id]

  root_block_device {
    volume_size           = 20
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true

    tags = {
      Name = "Client Root Volume"
    }
  }

  # User data for client setup
  user_data = <<-EOF
    #!/bin/bash
    apt update
    apt upgrade -y
  EOF

  tags = {
    Name        = "NAS Client"
    Environment = terraform.workspace
    Type        = "Client"
  }

  lifecycle {
    ignore_changes = [ami]
  }
}

# Outputs
output "nas_public_ip" {
  description = "Public IP of NAS server"
  value       = aws_instance.nas.public_ip
}

output "nas_private_ip" {
  description = "Private IP of NAS server"
  value       = aws_instance.nas.private_ip
}

output "client_public_ip" {
  description = "Public IP of client"
  value       = aws_instance.client.public_ip
}

output "client_private_ip" {
  description = "Private IP of client"
  value       = aws_instance.client.private_ip
}

output "ssh_private_key_path" {
  description = "Path to SSH private key"
  value       = local_file.pem_file.filename
}

output "ssh_connection_nas" {
  description = "SSH connection command for NAS"
  value       = "ssh -i ${local_file.pem_file.filename} ec2-user@${aws_instance.nas.public_ip}"
}

output "ssh_connection_client" {
  description = "SSH connection command for Client"
  value       = "ssh -i ${local_file.pem_file.filename} ec2-user@${aws_instance.client.public_ip}"
}