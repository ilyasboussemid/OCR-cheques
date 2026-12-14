terraform {
  backend "s3" {
    bucket       = "ilyas-cheque-ocr-terraform-state"
    key          = "cheque-ocr-serverless/dev/terraform.tfstate"
    region       = "eu-west-3"
    encrypt      = true
    use_lockfile = true
  }
}