-- Run once in the dedicated application database, as its owner, after the
-- coordinator has initialized both schemas. Provision a password separately.
BEGIN;
SET LOCAL lock_timeout = '3s';
CREATE ROLE dispatch_web_reader LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT CONNECTION LIMIT 12;
ALTER ROLE dispatch_web_reader SET default_transaction_read_only = on;
ALTER ROLE dispatch_web_reader SET statement_timeout = '15s';
DO $grant$
BEGIN
  EXECUTE format('GRANT CONNECT ON DATABASE %I TO dispatch_web_reader', current_database());
END
$grant$;
GRANT USAGE ON SCHEMA dispatch_pi, dispatch_cloud TO dispatch_web_reader;
GRANT SELECT ON dispatch_pi.schema_version, dispatch_pi.durable_metadata,
  dispatch_pi.conversations, dispatch_pi.entries, dispatch_pi.tasks, dispatch_pi.submissions,
  dispatch_pi.documents, dispatch_pi.document_revisions, dispatch_pi.artifacts,
  dispatch_pi.record_ids TO dispatch_web_reader;
GRANT SELECT (agent_id, schedule_id, last_run_at, last_status, next_at, active_run_key)
  ON dispatch_cloud.schedules TO dispatch_web_reader;
COMMIT;
