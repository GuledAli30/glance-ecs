data "aws_route53_zone" "this" { name = var.domain_name }

module "vpc" {
  source = "./modules/vpc"
  name   = var.name
}

module "ecr" {
  source = "./modules/ecr"
  name   = var.name
}

module "acm" {
  source      = "./modules/acm"
  domain_name = var.domain_name
  zone_id     = data.aws_route53_zone.this.zone_id
}

module "alb" {
  source          = "./modules/alb"
  name            = var.name
  vpc_id          = module.vpc.vpc_id
  subnet_ids      = module.vpc.subnet_ids
  certificate_arn = module.acm.certificate_arn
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

resource "aws_route53_record" "app" {
  zone_id = data.aws_route53_zone.this.zone_id
  name    = var.domain_name
  type    = "A"
  alias {
    name                   = module.alb.dns_name
    zone_id                = module.alb.zone_id
    evaluate_target_health = true
  }
}