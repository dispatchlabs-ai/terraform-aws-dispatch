"""Shared, secret-safe static release publication helpers."""
import json
import os
import subprocess

class OperationError(Exception):
    """Only fixed, nonsecret messages belong in this exception."""


def require(condition, message):
    if not condition:
        raise OperationError(message)


def read_json(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        raise OperationError("Cannot read valid JSON input.") from None


def output(outputs, name):
    require(isinstance(outputs, dict) and name in outputs, "Required module output is absent.")
    value = outputs[name]
    # Accept raw module output objects or the normal `terraform output -json` envelope.
    if isinstance(value, dict) and {"value", "type", "sensitive"} <= set(value):
        require(not value["sensitive"], "Operator metadata must not be a sensitive output.")
        return value["value"]
    return value


class Aws:
    def __init__(self, account, region, profile=None):
        self.account = account
        self.command = ["aws", "--region", region, "--output", "json", "--no-cli-pager", "--no-cli-auto-prompt"]
        if profile:
            self.command += ["--profile", profile]

    def call(self, service, action, payload, extra_args=()):
        env = {**os.environ, "AWS_MAX_ATTEMPTS": "1", "AWS_RETRY_MODE": "standard",
               "AWS_PAGER": "", "AWS_CLI_AUTO_PROMPT": "off"}
        try:
            result = subprocess.run(self.command + [service, action, "--cli-input-json", json.dumps(payload)] + list(extra_args),
                                    capture_output=True, text=True, timeout=90, env=env)
            require(result.returncode == 0, "AWS call failed or has uncertain outcome; do not replay a mutation.")
            return json.loads(result.stdout)
        except (OSError, ValueError, subprocess.TimeoutExpired):
            raise OperationError("AWS call failed or has uncertain outcome; do not replay a mutation.") from None

    def verify_identity(self):
        require(self.call("sts", "get-caller-identity", {}).get("Account") == self.account,
                "AWS caller is not the expected account.")


def save_receipt(handle, receipt):
    handle.seek(0)
    json.dump(receipt, handle, indent=2)
    handle.write("\n")
    handle.truncate()
    handle.flush()
    os.fsync(handle.fileno())
