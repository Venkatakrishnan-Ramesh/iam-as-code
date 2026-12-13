mock_provider "aws" {}

run "audience_is_sts_only" {
  command = plan

  assert {
    condition     = aws_iam_openid_connect_provider.github.client_id_list == toset(["sts.amazonaws.com"])
    error_message = "only sts.amazonaws.com may be an accepted audience"
  }

  assert {
    condition     = aws_iam_openid_connect_provider.github.url == "https://token.actions.githubusercontent.com"
    error_message = "issuer must be GitHub's token endpoint"
  }
}
