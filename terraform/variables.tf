variable "aws_region" {
  description = "AWS region to deploy the monitoring stack into"
  type        = string
  default     = "ap-southeast-2"
}

variable "project_name" {
  description = "Project prefix for tagging AWS resources"
  type        = string
  default     = "nagios-ansible-stack"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "instance_type" {
  description = "EC2 instance type for Nagios server and monitored hosts (t2.micro/t3.micro are Free Tier eligible)"
  type        = string
  default     = "t3.micro"
}

variable "monitored_count" {
  description = "Number of monitored web server EC2 instances to provision"
  type        = number
  default     = 2
}

variable "allowed_ssh_cidr" {
  description = "CIDR block allowed to SSH into EC2 instances (restrict to your IP/32 in production)"
  type        = string
  default     = "0.0.0.0/0"
}

variable "allowed_http_cidr" {
  description = "CIDR block allowed to access Nagios Web UI and monitored web servers"
  type        = string
  default     = "0.0.0.0/0"
}

variable "ubuntu_ami_id" {
  description = "Ubuntu 22.04 LTS AMI ID (bypasses ec2:DescribeImages when SCP restricts it)"
  type        = string
  default     = "ami-0663918c81e287db1"
}
