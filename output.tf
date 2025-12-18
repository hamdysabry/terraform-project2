output "alb_dns" {
  value = aws_lb.app_lb.dns_name
}
output "main_vpc" { 
  value = aws_vpc.vpc_main.id
}
