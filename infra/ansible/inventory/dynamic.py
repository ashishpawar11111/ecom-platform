#!/usr/bin/env python3
"""Dynamic Ansible inventory from ``terraform output -json``."""

import json
from pathlib import Path


def output_value(outputs, name, default=None):
    """Return a Terraform output value without exposing output metadata."""
    return outputs.get(name, {}).get("value", default)


def main():
    output_file = Path(__file__).with_name("tf_outputs.json")
    with output_file.open(encoding="utf-8") as handle:
        outputs = json.load(handle)

    nginx_public_ip = output_value(outputs, "nginx_public_ip")
    nginx_private_ip = output_value(outputs, "nginx_private_ip")
    app_private_ips = output_value(outputs, "app_private_ips", [])

    inventory = {
        "all": {
            "vars": {
                "ansible_ssh_private_key_file": "~/.ssh/ecom-key.pem",
                "db_endpoint": output_value(outputs, "db_endpoint"),
                "db_port": output_value(outputs, "db_port", 5432),
                "db_name": output_value(outputs, "db_name"),
                "db_master_username": output_value(outputs, "db_master_username"),
                "db_master_user_secret_arn": output_value(outputs, "db_master_user_secret_arn"),
            }
        },
        "web_servers": {"hosts": [nginx_public_ip] if nginx_public_ip else []},
        "api_servers": {
            "hosts": app_private_ips,
            "vars": {
                "ansible_ssh_common_args": (
                    f"-o ProxyJump=ec2-user@{nginx_private_ip}" if nginx_private_ip else ""
                )
            },
        },
        "_meta": {"hostvars": {}},
    }

    print(json.dumps(inventory, indent=2))


if __name__ == "__main__":
    main()
