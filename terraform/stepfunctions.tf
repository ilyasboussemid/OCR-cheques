resource "aws_sfn_state_machine" "ocr_pipeline" {
  name     = var.step_function_name
  role_arn = aws_iam_role.stepfunctions_role.arn

  definition = jsonencode({
    Comment = "Pipeline OCR Serverless Traitement Cheques Bancaires (OpenCV + Tesseract)"
    StartAt = "ValidateDocument"
    States = {
      ValidateDocument = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        OutputPath = "$.Payload"
        Parameters = {
          FunctionName = "${aws_lambda_function.check_validator.arn}:$LATEST"
          "Payload.$"  = "$"
        }
        Retry = [
          {
            ErrorEquals     = ["Lambda.ServiceException", "Lambda.AWSLambdaException", "Lambda.TooManyRequestsException"]
            IntervalSeconds = 2
            MaxAttempts     = 2
            BackoffRate     = 2.0
          }
        ]
        Next = "AnalyzeChequeWithOCR"
      }

      AnalyzeChequeWithOCR = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        OutputPath = "$.Payload"
        Parameters = {
          FunctionName = "${aws_lambda_function.check_ocr_tesseract.arn}:$LATEST"
          "Payload.$"  = "$"
        }
        Retry = [
          {
            ErrorEquals     = ["Lambda.ServiceException", "Lambda.AWSLambdaException", "Lambda.TooManyRequestsException"]
            IntervalSeconds = 3
            MaxAttempts     = 2
            BackoffRate     = 2.0
          }
        ]
        Next = "PostProcessResults"
      }

      PostProcessResults = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        OutputPath = "$.Payload"
        Parameters = {
          FunctionName = "${aws_lambda_function.check_postprocessor.arn}:$LATEST"
          "Payload.$"  = "$"
        }
        Next = "SaveToDatabase"
      }

      SaveToDatabase = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        OutputPath = "$.Payload"
        Parameters = {
          FunctionName = "${aws_lambda_function.check_saver_dynamodb.arn}:$LATEST"
          "Payload.$"  = "$"
        }
        End = true
      }
    }
  })
}
