output "s3_bucket_name" {
  description = "Nom du bucket S3 de stockage des cheques"
  value       = aws_s3_bucket.cheques_storage.bucket
}

output "ecr_repository_url" {
  description = "URI du depot Amazon ECR pour l'image Docker OCR"
  value       = aws_ecr_repository.ocr_tesseract.repository_url
}

output "dynamodb_table_name" {
  description = "Nom de la table DynamoDB"
  value       = aws_dynamodb_table.cheques_transactions.name
}

output "step_function_arn" {
  description = "ARN de la machine a etats Step Functions"
  value       = aws_sfn_state_machine.ocr_pipeline.arn
}

output "api_endpoint" {
  description = "URL de base de l'API Gateway HTTP"
  value       = aws_apigatewayv2_api.cheque_ocr_api.api_endpoint
}

output "upload_route" {
  description = "Endpoint POST pour obtenir une URL pre-signee S3"
  value       = "${aws_apigatewayv2_api.cheque_ocr_api.api_endpoint}/upload"
}

output "get_cheque_route" {
  description = "Endpoint GET pour consulter le resultat d'un cheque"
  value       = "${aws_apigatewayv2_api.cheque_ocr_api.api_endpoint}/cheques/{id}"
}
