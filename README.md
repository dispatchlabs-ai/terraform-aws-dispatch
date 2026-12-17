# Dispatch on AWS

**Already running the Dispatch Cloud Coordinator on ECS?** Use the independent [read-only Web module](modules/cloud-web) to review live sessions, scheduled work and history through Google Workspace sign-in. It shares your existing listener, cluster and database. [Example caller](examples/cloud-web/main.tf).

## Central service and native workers

Terraform/OpenTofu infrastructure for the replacement **Web**, shared central
PostgreSQL service and outbound-connected native workers. Reuses the existing
VPC, protected RDS/Aurora, ECR, ECS, HTTPS/CloudFront, static delivery and S3 module.
Breaking unreleased contract: old company/project/auth stores, launcher,
controller handover, enrollment/operator jobs and tracing adapters are retired.
No old image compatibility or automatic data migration.

## Preparation

Start with [examples/complete](examples/complete) for foundation-only planning.
You supply both regional `aws` and `aws.edge` (`us-east-1`) provider configurations,
state backend, two AZs, network CIDR, domain/zone or certificate, immutable image
digests and a reviewed application release. Nothing is deployed by source checks.

`image` selects the Web/service image; optional `worker_image` selects the worker
release. Both must carry Dispatch's new binaries plus the **consumer's** authored
definitions, trusted authorization module and model/host bindings. Defaults keep
`desired_count=0`; workers are registered but never automatically scheduled or
replaced. There is no second execution coordinator/launcher. For replaceable EC2
runs use Dispatch Fleet in its existing owning infrastructure, not a parallel ECS
scheduler. Do not point this breaking module at an existing installation without
a separately reviewed resource/data transition.

## Application input

`application` is null for foundation only; otherwise it contains:

- `origin`: exact HTTPS browser origin.
- `database_url_secret_arn`, `database_ca_pem`: private service URL reference and
  public verified CA; SQL credentials reach **only backend**. Provision a dedicated
  application database/user separately; the removed seven-database initializer
  is not run. First write installs the shared native schema.
- `central_config`: Backend's `CentralConfig`, including `runs` with native work
  scope, authorized agents and token file `/tmp/dispatch-bootstrap/worker-token`.
  Module overrides database file paths and worker bind `0.0.0.0:4321`.
- `auth_module`: absolute module in the immutable image exporting async
  `authorize(request)`. It must verify actual session/credential and authorize all
  configured runs; no fake login/per-user-grants product is supplied.
- `auth_secret_arns`: optional filename → Secrets Manager ARN for that adapter;
  values are materialized privately under `/tmp/dispatch-bootstrap`.
- `worker_config`: Workers' configuration with `run`, `names`, definitions and
  host model settings; module sets outbound HTTPS service URL, scoped token path,
  persistent `stateRoot=/data/native` and `host.cwd=/data/workspace`.
- `worker_token_secret_arn`: at least 32 random characters scoped to this run.

Only **references and public configuration** enter Terraform. Never put secret
values, connection strings, credentials or private operational data in inputs.
`dispatch-bootstrap backend|worker` materializes 0600 files then execs the matching
component. Backend receives database and scoped worker/auth secrets; worker never
receives database credentials or SQL network permission. Provider credentials
are supplied by the consumer's reviewed host/gateway mechanism, not baked into images.

## Routing, persistence and operation

HTTPS listener 443 routes browser Web/API; exact viewer Host/Origin is preserved.
CloudFront static assets stay private behind OAC, API/SSE responses are uncached.
Private callback listener 8443 accepts only `/workers` WebSocket upgrades and
forwards to central port 4321. Worker initiates WSS with a scoped Bearer token;
there is no worker inbound port and only backend can reach PostgreSQL 5432.
Secret-free `/health` backs target health checks. TLS terminates at the private
ALB; its internal SG-restricted target hop uses HTTP. Worker trusts the configured
public certificate chain (or consumer Node trust configuration).

Worker `/data` is encrypted persistent EFS through a TLS/IAM access point. It
retains workspace, local native owner metadata and artifact bytes; PostgreSQL
retains authoritative native records and remote mutation receipts. Back up these
with original definitions/releases/credentials after stopping owners. Neither EFS
nor an advisory lock proves an uncertain executor stopped.

Backend replacement is **stop-first**: no claimed controller handover. A central
restart never reassigns retained worker sessions. A worker process crash/disconnect
never permits timeout takeover; verify its exact old process/task terminated,
reconcile effects and deliberately retire its PG session offline before replacing.
Do not run two workers with the same work scope. Existing Fleet fencing remains
its own contract; this module does not implement fleet scheduling or autoscaling.

Destroy is not a recovery procedure. Persistent DB/EFS/artifact protections remain;
do not remove data or secrets to make ownership conflicts disappear. Activate only
after reviewed plans and deployment-specific authorization, TLS, provider, EFS,
native retry/recovery and model qualification. No live apply is part of this change.

## Checks and qualification

`make check` uses Terraform **and** OpenTofu validation/mock plans and surviving
module/static-publication checks. Application Dispatch itself prohibits automated
tests; module checks do not execute application suites or connect to AWS. Actual
new Web/service/worker local composition is qualified separately in Dispatch with
synthetic provider and isolated PostgreSQL. Source checks are not fresh-account,
production identity, external inference or live AWS installation qualification.

Private task receipts hold exact versions/results. [Changelog](CHANGELOG.md),
[MIT](LICENSE). Existing historical release/cost documents do not promise a
published release of this new contract.

CloudFront applies the Web document CSP/security response-header policy to the
actual static shell and assets as well as API delivery. Remote Markdown images,
cross-origin connections and framing are blocked by the document policy, not
assumed from API headers. Standalone frontend archives include component licenses,
Apache NOTICE, attribution and the generated bundled-dependency license report;
the immutable publisher preserves these release-relative paths unchanged.
