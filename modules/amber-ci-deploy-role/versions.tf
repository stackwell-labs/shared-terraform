terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # 5.81 made the OIDC provider's thumbprint_list optional: STS checks
      # amber-ci's tokens against its JWKS, never a thumbprint (amber-ci#69).
      version = ">= 5.81, < 7.0"
    }
  }
}
