# Read-only Web for an existing Dispatch Cloud Coordinator

Review retained conversations, scheduled runs and live tool activity in an authenticated browser. This independent Terraform/OpenTofu submodule uses the existing AWS coordinator's PostgreSQL stores. It never starts an agent, runs a scheduler or takes the writer lock.

[Example caller](../../examples/cloud-web/main.tf) · [Inputs](variables.tf) · [Outputs](outputs.tf) · [Reader grants](reader.sql)

For a standalone usage and budget site use [Web access](access/README.md) directly. The reader and standalone site use the same authentication boundary. Keep access groups separate. An agent budget manager does not need conversation access.

## Try it without AWS

From a clean checkout run `make check-cloud-web` with Terraform and OpenTofu (1.12.6 or later, below 2.0). Run `node --test scripts/test_cloud_web_versions.mjs` to verify the reader version guard. Both infrastructure tools validate the example with the DNS provider alias and exercise the module with mock AWS providers. No credentials or apply are required.

For an agent-assisted review, ask “Inspect the cloud-web example against our coordinator, identify missing inputs, and show the proposed plan without applying it.” Keep the state and private inputs in the installation repository.

## Connect a deployment

1. Start with an existing, dedicated Cloud Coordinator database on RDS PostgreSQL, ECS cluster, private subnets, HTTPS ALB listener and Route 53 zone. Use a dedicated hostname and a rule priority ahead of any overlapping path rules. The ALB needs internet access for Cognito. The tasks need outbound HTTPS for ECR, logs, Secrets Manager and ALB signing keys. The module adds security group rules, including HTTPS egress from the ALB. Check for duplicate or conflicting rules first.
2. Adapt the example in your infrastructure repository. Replace the relative source with `git::https://github.com/dispatchlabs-ai/terraform-aws-dispatch.git//modules/cloud-web?ref=<full-commit>`. Use the same commit for the image builder below. Supply the regional AWS provider and `aws.dns` (the same provider is fine). Always use a private, encrypted state backend. Terraform state contains the generated Cognito client secret.
3. Start a Google Workspace custom SAML app with access off. Copy its public PEM certificate and IdP ID. Pass those values, a unique Cognito domain prefix, an exact lowercase viewer list, and the coordinator's `storeNamespace` and display label. Leave `image_digest` null, review the plan and apply. This creates the ECR repository, secret container, DNS validation, identity resources and supporting infrastructure. The Web task, host rule and site alias stay off.
4. Copy the `saml` output into the Workspace app's entity ID and ACS URL. Use primary email as the Name ID and map Primary email to the attribute `email`. Leave the app off for everyone and enable only a restricted viewer group. Map just that group's membership to the SAML attribute `groups`. Its exact display name defaults to `Dispatch Viewers` and can be set through `google.viewer_group`. Set up this mapping **before upgrading** an existing reader and rebuild the image. Review the resource moves into `module.access` and stop if a pool or domain would be replaced. A viewer must also appear in the service allowlist. All viewers can read **every** session, tool result and artifact in this installation. Use separate deployments and databases for separate trust boundaries. The namespace filters sessions and cannot enforce tenant isolation.
5. For a new reader, run [reader.sql](reader.sql) once as the owner in that database. Set the role password using a private provisioning job or an interactive database password prompt, then store the same raw password in the secret identified by `reader_secret_arn`. Keep passwords out of Terraform, command arguments and build contexts. For an existing reader, verify the grants and default read-only setting instead of recreating it. The task receives only this reader password.
6. Build and push the deployment image. Set the full ECR digest as `image_digest`, review the plan, then apply. Validate the target's health, signed-out redirects on the site and APIs, a permitted login, agent artwork, historical Chats and an active or completed scheduled Run. The ALB is internet-facing. Session data requires sign-in. TLS terminates at the ALB, the private target uses HTTP on 4319 and PostgreSQL uses verified TLS on 5432.

## Build an agent release

The optional image builder is a development dependency installed from this repository by commit. It is not distributed through the npm registry. In an npm application with a lockfile, install matching Dispatch Web, Runner, Backend and PostgreSQL packages (all 0.74.0, all 0.74.1, all 0.74.2, all 0.74.3, all 0.75.0, all 0.76.1, all 0.77.1, all 0.78.0, all 0.79.0, all 0.80.1, all 0.80.2 or all 0.82.0), `@earendil-works/chord` 1.10.0 and `aws-jwt-verify` 5.2.1 as production dependencies. Use Node 24.22.1 or later and Docker with Linux ARM64 build support.

```sh
# Set REV to the reviewed 40-character commit, REPOSITORY to the module's
# repository_url output and TAG to an unused release identifier.
npm install --save-dev "https://codeload.github.com/dispatchlabs-ai/terraform-aws-dispatch/tar.gz/$REV"
npm ci
npm exec -- dispatch-build-cloud-web "$REPOSITORY:$TAG"
# After authenticating Docker to your own registry:
docker push "$REPOSITORY:$TAG"
```

The build invokes the standard Dispatch catalog and agent loader on trusted definitions in `agents/` or the application root. Place `avatar.png`, `avatar.jpg`, `avatar.jpeg` or `avatar.webp` beside the corresponding `agent.md`. No avatar path, individual agent list or schedule list goes into Terraform. Rebuild and roll out the image after changes. Images reflect the deployed release, including for historical sessions. Agents without artwork use the standard initials.

Keep build inputs self-contained. Definitions and skills may execute application code during discovery. Use a trusted builder and keep credentials outside those directories. Only catalog descriptions, IDs, recognized artwork, schedule metadata and explicitly selected assignments are exported from the definitions stage. The final container runs as a non-root user on a read-only filesystem. It includes production dependencies, the Web reader and the public CA bundles.

## Optional assignment inspection

By default the image contains no prompt or command definitions from schedules. To share one, list its exact agent and schedule IDs in the application’s `package.json`, for example `"dispatchWeb": {"scheduleDetails": {"assistant": ["weekly-review"]}}`. Rebuild with matching Dispatch packages. Set `schedule_detail_viewers` in the module to a subset of `viewers`. Only these users can retrieve an individual assignment. The schedule list omits definitions for everyone.

Review the actual prompts and command arguments before opting in. They become readable by anyone with access to the private image. Keep secrets out of definitions. Rebuild when definitions change. The displayed assignment is from the deployed image, even when a linked run predates that image.

## Operations and boundaries

- The companion image targets the Cloud Coordinator store layout of the Dispatch releases listed above. A scoped Node import hook supplies the reader to the released Web server. Keep this binding, database layout and Web release under review on upgrades. The root module for central native workers has a different runtime contract.
- Session activity reflects committed records, including unfinished tasks. A browser stream refreshes as the store advances. Uncommitted tokens and purged history cannot be reconstructed. Only registered schedules with a matching deployed definition appear in the schedule list.
- The service validates signed ALB identities and rejects non-GET requests. The user pool has no self-registration. The listener session lasts one hour. Event streams reconnect at least every five minutes. To revoke an individual promptly, remove that address from the service allowlist, roll out the task and revoke Workspace access. To take the endpoint offline remove the listener input, after checking shared listener fallbacks.
- Release by digest. Retain the previous image and configuration for rollback. The pool has deletion protection. Review state moves and identity, DNS, database and network ownership before adopting an existing installation.
