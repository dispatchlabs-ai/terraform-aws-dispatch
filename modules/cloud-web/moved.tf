# Keep existing pools, clients and public URLs when upgrading the reader.
moved {
  from = aws_cognito_user_pool.web
  to   = module.access.aws_cognito_user_pool.web
}
moved {
  from = aws_cognito_user_pool_domain.web
  to   = module.access.aws_cognito_user_pool_domain.web
}
moved {
  from = aws_cognito_identity_provider.web
  to   = module.access.aws_cognito_identity_provider.web
}
moved {
  from = aws_cognito_user_pool_client.web
  to   = module.access.aws_cognito_user_pool_client.web
}
moved {
  from = aws_lb_listener_rule.web
  to   = module.access.aws_lb_listener_rule.web
}
