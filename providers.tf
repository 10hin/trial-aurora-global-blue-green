terraform {
  required_version = "~> 1.11.0"
  required_providers {
    aws = {
      source  = "registry.terraform.io/hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  alias  = "japaneast"
  region = "ap-northeast-1"
  default_tags {
    tags = {
      Purpose = "TrialAuroraGlobalBlueGreen"
    }
  }
}

provider "aws" {
  alias  = "japanwest"
  region = "ap-northeast-3"
  default_tags {
    tags = {
      Purpose = "TrialAuroraGlobalBlueGreen"
    }
  }
}
