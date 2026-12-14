resource "aws_apigatewayv2_api" "cheque_ocr_api" {
  name          = "${var.project_name}-http-api"
  protocol_type = "HTTP"

  cors_configuration {
    allow_origins = ["*"]
    allow_methods = ["GET", "POST", "OPTIONS"]
    allow_headers = ["content-type", "authorization"]
    max_age       = 300
  }
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.cheque_ocr_api.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_burst_limit = var.api_throttle_burst_limit
    throttling_rate_limit  = var.api_throttle_rate_limit
  }
}

# ------------------------------------------------------------------------------
# Route 1 : POST /upload -> generate-upload-url
# ------------------------------------------------------------------------------
resource "aws_apigatewayv2_integration" "upload_url" {
  api_id                 = aws_apigatewayv2_api.cheque_ocr_api.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.generate_upload_url.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "upload_url" {
  api_id    = aws_apigatewayv2_api.cheque_ocr_api.id
  route_key = "POST /upload"
  target    = "integrations/${aws_apigatewayv2_integration.upload_url.id}"
}

resource "aws_lambda_permission" "api_gw_upload_url" {
  statement_id  = "AllowExecutionFromAPIGatewayUpload"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.generate_upload_url.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.cheque_ocr_api.execution_arn}/*/*"
}

# ------------------------------------------------------------------------------
# Route 2 : GET /cheques/{id} -> get-cheque-data
# ------------------------------------------------------------------------------
resource "aws_apigatewayv2_integration" "get_cheque" {
  api_id                 = aws_apigatewayv2_api.cheque_ocr_api.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.get_cheque_data.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "get_cheque" {
  api_id    = aws_apigatewayv2_api.cheque_ocr_api.id
  route_key = "GET /cheques/{id}"
  target    = "integrations/${aws_apigatewayv2_integration.get_cheque.id}"
}

resource "aws_lambda_permission" "api_gw_get_cheque" {
  statement_id  = "AllowExecutionFromAPIGatewayGetCheque"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.get_cheque_data.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.cheque_ocr_api.execution_arn}/*/*"
}
