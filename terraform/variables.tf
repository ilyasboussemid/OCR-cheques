variable "aws_region" {
  description = "Region AWS de deploiement"
  type        = string
  default     = "eu-west-3"
}

variable "project_name" {
  description = "Nom logique du projet pour le tagging"
  type        = string
  default     = "cheque-ocr-serverless"
}

variable "environment" {
  description = "Environnement (dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "s3_bucket_name" {
  description = "Nom globalement unique du bucket S3 de stockage des cheques"
  type        = string
  default     = "cheques-images-s3storage"
}

variable "dynamodb_table_name" {
  description = "Nom de la table DynamoDB stockant les transactions extraites"
  type        = string
  default     = "cheques-transactions"
}

variable "ecr_repository_name" {
  description = "Nom du depot ECR pour l'image Docker OCR Tesseract/OpenCV"
  type        = string
  default     = "check-ocr-tesseract"
}

variable "ocr_image_tag" {
  description = "Tag de l'image Docker dans ECR"
  type        = string
  default     = "latest"
}

variable "step_function_name" {
  description = "Nom de la machine a etats AWS Step Functions"
  type        = string
  default     = "OCR-stepfunctions"
}

variable "log_retention_days" {
  description = "Duree de retention des logs CloudWatch (en jours)"
  type        = number
  default     = 7
}

variable "api_throttle_rate_limit" {
  description = "Limite de requetes par seconde sur l'API Gateway (protection anti-abus)"
  type        = number
  default     = 5
}

variable "api_throttle_burst_limit" {
  description = "Limite de rafale sur l'API Gateway"
  type        = number
  default     = 5
}

variable "enable_zero_spend_budget" {
  description = "Activer une alerte AWS Budgets a 0.01 USD (necessite budget_alert_email)"
  type        = bool
  default     = false
}

variable "budget_alert_email" {
  description = "Adresse email pour recevoir l'alerte de depassement de cout"
  type        = string
  default     = ""
}
