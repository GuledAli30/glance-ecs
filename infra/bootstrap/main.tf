terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
  backend "s3" {
    bucket       = "glance-tfstate-guledali"
    key          = "bootstrap/terraform.tfstate"
    region       = "eu-west-2"
    use_lockfile = true
  }
}

provider "aws" {
  region = "eu-west-2"

  default_tags {
    tags = { Project = "glance-ecs", ManagedBy = "terraform" }
  }
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "github_actions" {
  name = "glance-github-actions"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = ["sts:AssumeRoleWithWebIdentity", "sts:TagSession"]
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        StringLike = {
          "token.actions.githubusercontent.com:sub" = [
            "repo:GuledAli30@109614448/glance-ecs@1497271269:ref:refs/heads/main",
            "repo:GuledAli30@109614448/glance-ecs@1497271269:pull_request",
          ]
        }
      }
    }]
  })
}


resource "aws_iam_policy" "ci" {
  name = "glance-github-actions-ci"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "State", Effect = "Allow", Action = ["s3:ListBucket"],
      Resource = "arn:aws:s3:::glance-tfstate-guledali" },
      { Sid    = "StateObjects", Effect = "Allow",
        Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      Resource = "arn:aws:s3:::glance-tfstate-guledali/glance/*" },
      { Sid = "Services", Effect = "Allow", Resource = "*", Action = [
        "ecs:*", "ecr:*", "elasticloadbalancing:*", "logs:*",
        "acm:*", "route53:*", "sts:GetCallerIdentity",
        "ec2:Describe*", "ec2:*Vpc*", "ec2:*Subnet*", "ec2:*SecurityGroup*",
        "ec2:*InternetGateway*", "ec2:*RouteTable*", "ec2:*Route",
      "ec2:CreateTags", "ec2:DeleteTags"] },
      { Sid = "ProjectRoles", Effect = "Allow", Action = ["iam:*"],
      Resource = "arn:aws:iam::*:role/glance-*" },
      { Sid = "ReadPolicies", Effect = "Allow",
      Action = ["iam:GetPolicy", "iam:GetPolicyVersion", "iam:ListPolicies"], Resource = "*" },
      { Sid = "ServiceLinkedRoles", Effect = "Allow", Action = "iam:CreateServiceLinkedRole",
        Resource = "*", Condition = { StringLike = { "iam:AWSServiceName" = [
      "ecs.amazonaws.com", "elasticloadbalancing.amazonaws.com"] } } },
      { Sid = "NoSelfEdit", Effect = "Deny", Action = ["iam:*"],
      Resource = aws_iam_role.github_actions.arn },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ci" {
  role       = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.ci.arn
}

output "role_arn" { value = aws_iam_role.github_actions.arn }