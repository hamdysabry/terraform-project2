variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}
variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}
variable "availability_zone" {
  description = "Availability zone"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}
variable "public_subnets" {
  type = list(string)
  
}

variable "private_subnets" {
  type = list(string)
}
variable "instance_type" {
    type = string
    default = "t2.micro"
  
}