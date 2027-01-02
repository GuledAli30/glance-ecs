data "aws_route53_zone" "this" { name = var.domain_name }

module "vpc" {
  source = "./modules/vpc"
  name   = var.name
}

module "ecr" {
  source = "./modules/ecr"
  name   = var.name
}

module "dns" {
  source       = "./modules/dns"
  domain_name  = var.domain_name
  zone_id      = data.aws_route53_zone.this.zone_id
  alb_dns_name = module.alb.dns_name
  alb_zone_id  = module.alb.zone_id
}

module "alb" {
  source          = "./modules/alb"
  name            = var.name
  vpc_id          = module.vpc.vpc_id
  subnet_ids      = module.vpc.subnet_ids
  certificate_arn = module.dns.certificate_arn
}

module "ecs" {
  source           = "./modules/ecs"
  name             = var.name
  region           = var.region
  vpc_id           = module.vpc.vpc_id
  subnet_ids       = module.vpc.subnet_ids
  alb_sg_id        = module.alb.alb_sg_id
  target_group_arn = module.alb.target_group_arn
  image            = "${module.ecr.repository_url}:${var.image_tag}"
  image_tag        = var.image_tag
  cpu              = 256
  memory           = 512
}
