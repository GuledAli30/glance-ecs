output "url" { value = "https://${var.domain_name}" }
output "ecr_url" { value = module.ecr.repository_url }
output "cluster_name" { value = module.ecs.cluster_name }
output "service_name" { value = module.ecs.service_name }