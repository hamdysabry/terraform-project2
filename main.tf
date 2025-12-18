resource "aws_vpc" "vpc_main" {
  cidr_block = var.vpc_cidr
  tags = {
    Name = "main_vpc"
  }
}
resource "aws_subnet" "public" {
  count = length(var.public_subnets)
  vpc_id                  = aws_vpc.vpc_main.id
  cidr_block              = var.public_subnets[count.index]
  availability_zone       = var.availability_zone[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name = "public_subnet_${count.index + 1}"
  }
}
resource "aws_subnet" "private" {
  count = length(var.private_subnets)
  vpc_id            = aws_vpc.vpc_main.id
  cidr_block        = var.private_subnets[count.index]
  availability_zone = var.availability_zone[count.index]

  tags = {
    Name = "private_subnet_${count.index + 1}"
  }
}
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.vpc_main.id

  tags = {
    Name = "main_igw"
  }
}
resource "aws_eip" "name" {
    domain = "vpc"
  
}
resource "aws_nat_gateway" "name" {
  allocation_id = aws_eip.name.id
  subnet_id     = aws_subnet.public[1].id

  tags = {
    Name = "main_nat"
  }
}
resource "aws_route_table" "public_rt" {

    vpc_id = aws_vpc.vpc_main.id
    
    route {
        cidr_block = "0.0.0.0/0"
        gateway_id = aws_internet_gateway.igw.id
    }    
    tags = {
        Name = "public_rt"
    }
}
resource "aws_route_table_association" "public_rta" {
    count = length(aws_subnet.public)
    subnet_id      = aws_subnet.public[count.index].id
    route_table_id = aws_route_table.public_rt.id
}
resource "aws_route_table" "private_rt" {
    vpc_id = aws_vpc.vpc_main.id
    route {
        cidr_block = "0.0.0.0/0"
        nat_gateway_id = aws_nat_gateway.name.id    
    }
    tags = {
        Name = "private_rt"
    }
}
resource "aws_route_table_association" "private_rta" {
    count = length(aws_subnet.private)
    subnet_id      = aws_subnet.private[count.index].id
    route_table_id = aws_route_table.private_rt.id
}
resource "aws_security_group" "alb_sg" {
  name        = "alb_sg"
  description = "Allow HTTP traffic"
  vpc_id      = aws_vpc.vpc_main.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
    egress {
        from_port   = 0
        to_port     = 0
        protocol    = "-1"
        cidr_blocks = ["0.0.0.0/0"]
  }

}
resource "aws_security_group" "private_ec2_sg" {
  vpc_id = aws_vpc.vpc_main.id

  ingress {
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }
    egress {
        from_port   = 0
        to_port     = 0
        protocol    = "-1"
        cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_instance" "private_ec2" {
  count = 2
  ami           = data.aws_ami.amazon_linux.id
  instance_type = var.instance_type
  subnet_id     = aws_subnet.private[count.index].id
  security_groups = [aws_security_group.private_ec2_sg.id]

  tags = {
    Name = "private_ec2_instance"
  }
  user_data = file("setup_apache.sh")
  
}
resource "aws_s3_bucket" "alb_log" {
  bucket = "lab2-terra-alb-logs"

  tags = {
    Name        = "My bucket"
    Environment = "Dev"
  }
} 
resource "aws_s3_bucket_policy" "alb_log_policy" {
  bucket = aws_s3_bucket.alb_log.id
    policy = jsonencode({
        Version = "2012-10-17"  
        Statement = [
        {
            Sid       = "AWSLoadBalancerLogsPolicy"
            Effect    = "Allow"
            Principal = {
             Service = "elasticloadbalancing.amazonaws.com"
            }
            Action    = "s3:PutObject"
            Resource  = "${aws_s3_bucket.alb_log.arn}/*"
        }
        ]
    })
}
resource "aws_lb" "app_lb" {
  name               = "app-lb"
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = aws_subnet.public[*].id

  access_logs {
    bucket  = aws_s3_bucket.alb_log.bucket
    enabled = true
    prefix  = "my-app"
  }

  tags = {
    Name = "app_lb"
  }
}
resource "aws_lb_target_group" "app_tg" {
  name     = "app-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.vpc_main.id

  health_check {
    path                = "/"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = {
    Name = "app_tg"
  }
}
resource "aws_lb_listener" "app_lb_listener" {
  load_balancer_arn = aws_lb.app_lb.arn
  port              = "80"
  protocol          = "HTTP"    

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app_tg.arn   
  }
}
resource "aws_lb_target_group_attachment" "app_tg_attachment" {
  count            = length(aws_instance.private_ec2)
  target_group_arn = aws_lb_target_group.app_tg.arn
  target_id        = aws_instance.private_ec2[count.index].id
  port             = 80
}