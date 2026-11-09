locals {
  bootstrap_directory = "/tmp/dispatch-bootstrap"
  # Consumer configurations select definitions, native work scopes and host
  # authority. Only backend gets a database URL; worker gets a scoped token.
  public_files = var.application == null ? {} : {
    backend = {
      "database-ca.pem" = var.application.database_ca_pem
      "central.json" = jsonencode(merge(var.application.central_config, {
        databaseUrlFile = "${local.bootstrap_directory}/database-url"
        databaseCaFile  = "${local.bootstrap_directory}/database-ca.pem"
        workerHost      = "0.0.0.0"
        workerPort      = 4321
      }))
    }
    worker = { "worker.json" = jsonencode(merge(var.application.worker_config, {
      tokenFile = "${local.bootstrap_directory}/worker-token"
      service   = "https://${local.backend_callback_hostname}:8443"
      stateRoot = "/data/native"
      host      = merge(var.application.worker_config.host, { cwd = "/data/workspace" })
    })) }
  }
  secret_files = var.application == null ? {} : {
    backend = merge({ "database-url" = var.application.database_url_secret_arn, "worker-token" = var.application.worker_token_secret_arn }, var.application.auth_secret_arns)
    worker  = { "worker-token" = var.application.worker_token_secret_arn }
  }
  role_environment = var.application == null ? {} : {
    backend = {
      DISPATCH_CENTRAL_CONFIG = "${local.bootstrap_directory}/central.json"
      DISPATCH_ORIGIN         = var.application.origin
      DISPATCH_AUTH_MODULE    = var.application.auth_module
      DISPATCH_HOST           = "0.0.0.0"
      DISPATCH_PORT           = "3001"
    }
    worker = { DISPATCH_WORKER_CONFIG = "${local.bootstrap_directory}/worker.json" }
  }
  generated_services = var.application == null ? {} : {
    for role in ["backend", "worker"] : role => {
      environment = merge(local.role_environment[role], {
        for name, value in local.public_files[role] : "DISPATCH_FILE_${upper(replace(name, "/[^A-Za-z0-9]/", "_"))}" => value
        }, {
        DISPATCH_BOOTSTRAP_FILES = jsonencode(merge(
          { for name, value in local.public_files[role] : name => { env = "DISPATCH_FILE_${upper(replace(name, "/[^A-Za-z0-9]/", "_"))}", encoding = "utf8" } },
          { for name, arn in local.secret_files[role] : name => { env = "DISPATCH_SECRET_${upper(replace(name, "/[^A-Za-z0-9]/", "_"))}", encoding = "utf8" } }
        ))
      })
      secrets = { for name, arn in local.secret_files[role] : "DISPATCH_SECRET_${upper(replace(name, "/[^A-Za-z0-9]/", "_"))}" => arn }
    }
  }
}
