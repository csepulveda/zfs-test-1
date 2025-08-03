variable "profile" {
  description = "AWS profile to use"
  type        = string
  default     = "cb"
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

variable "allowed_ssh_ips" {
  description = "List of IPs allowed to SSH"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "m5.large"
}

variable "ubuntu_version" {
  description = "Ubuntu version (e.g., 20.04, 22.04, 24.04)"
  type        = string
  default     = "22.04"
}

variable "architecture" {
  description = "Instance architecture (amd64 or arm64)"
  type        = string
  default     = "amd64"
}