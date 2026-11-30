# AMI ID is passed via var.ubuntu_ami_id (Canonical Ubuntu 22.04 LTS) to avoid ec2:DescribeImages SCP blocks

# Generate an SSH key pair for Ansible & administrative access
resource "tls_private_key" "stack_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "stack_key" {
  key_name   = "${var.project_name}-key"
  public_key = tls_private_key.stack_key.public_key_openssh

  tags = {
    Name    = "${var.project_name}-key"
    Project = var.project_name
  }
}

resource "local_file" "private_key" {
  content         = tls_private_key.stack_key.private_key_pem
  filename        = "${path.module}/../ansible/keys/${var.project_name}.pem"
  file_permission = "0400"
}

# Networking: VPC, Subnet, Internet Gateway, Route Table
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name    = "${var.project_name}-vpc"
    Project = var.project_name
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name    = "${var.project_name}-igw"
    Project = var.project_name
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidr
  map_public_ip_on_launch = true

  tags = {
    Name    = "${var.project_name}-public-subnet"
    Project = var.project_name
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name    = "${var.project_name}-public-rt"
    Project = var.project_name
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# Security Group for Nagios Server
resource "aws_security_group" "nagios_sg" {
  name        = "${var.project_name}-nagios-sg"
  description = "Allow SSH and HTTP (Nagios Web UI)"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH access for Ansible and admin"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  ingress {
    description = "Nagios Web UI (Apache HTTP)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.allowed_http_cidr]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-nagios-sg"
    Project = var.project_name
  }
}

# Security Group for Monitored Web Hosts
resource "aws_security_group" "monitored_sg" {
  name        = "${var.project_name}-monitored-sg"
  description = "Allow SSH, HTTP, and NRPE/ICMP only from Nagios Server"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH access for Ansible and admin"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  ingress {
    description = "Nginx Web Server HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.allowed_http_cidr]
  }

  ingress {
    description     = "NRPE checks from Nagios Server only"
    from_port       = 5666
    to_port         = 5666
    protocol        = "tcp"
    security_groups = [aws_security_group.nagios_sg.id]
  }

  ingress {
    description     = "ICMP ping from Nagios Server only"
    from_port       = -1
    to_port         = -1
    protocol        = "icmp"
    security_groups = [aws_security_group.nagios_sg.id]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-monitored-sg"
    Project = var.project_name
  }
}

# EC2 Instance: Nagios Core Server
resource "aws_instance" "nagios_server" {
  ami                         = var.ubuntu_ami_id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.nagios_sg.id]
  key_name                    = aws_key_pair.stack_key.key_name
  associate_public_ip_address = true

  tags = {
    Name    = "${var.project_name}-nagios-server"
    Role    = "nagios"
    Project = var.project_name
  }
}

# EC2 Instances: Monitored Web Servers
resource "aws_instance" "monitored_hosts" {
  count                       = var.monitored_count
  ami                         = var.ubuntu_ami_id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.monitored_sg.id]
  key_name                    = aws_key_pair.stack_key.key_name
  associate_public_ip_address = true

  tags = {
    Name    = "${var.project_name}-web${count.index + 1}"
    Role    = "monitored"
    Project = var.project_name
  }
}

# Dynamically generate Ansible inventory from Terraform state
resource "local_file" "ansible_inventory" {
  content = templatefile("${path.module}/templates/inventory.ini.tftpl", {
    nagios_public_ip  = aws_instance.nagios_server.public_ip
    nagios_private_ip = aws_instance.nagios_server.private_ip
    monitored_hosts   = aws_instance.monitored_hosts
    private_key_path  = "keys/${var.project_name}.pem"
  })
  filename        = "${path.module}/../ansible/inventory/hosts.ini"
  file_permission = "0644"
}
