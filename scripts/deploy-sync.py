import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import uuid


def deploy():
    scripts = Path(__file__).resolve().parent
    repo = scripts.parent
    server = repo / "server" / "sync-server"
    config = scripts / "local-deploy.json"
    host = os.environ.get("STERM_DEPLOY_SSH")
    if not host and config.is_file():
        host = json.loads(config.read_text(encoding="utf-8-sig"))["sshTarget"]
    host = host or "orangepi"
    if not re.fullmatch(r"(?:[\w][\w.-]*@)?[a-zA-Z0-9][a-zA-Z0-9.-]*", host):
        sys.exit("Specify an SSH alias or user@host in STERM_DEPLOY_SSH.")

    options = ["-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes", "-o", "ConnectTimeout=15"]
    ssh = ["ssh", *options, host]
    root = "/srv/projects/sterm-sync-server"
    stage = f"{root}/.upload-{uuid.uuid4().hex}"
    subprocess.run([*ssh, 'test "$(uname -m)" = aarch64 && docker info >/dev/null && docker compose version'], check=True)
    labels = []
    if os.environ.get("GITHUB_ACTIONS") == "true":
        labels = ["--label", f"org.opencontainers.image.revision={os.environ['GITHUB_SHA']}"]
    with tempfile.TemporaryDirectory(prefix="sterm-sync-") as work:
        subprocess.run(
            ["docker", "buildx", "build", "--platform", "linux/arm64",
             "--tag", "sterm-sync-server:incoming", *labels, "--file", server / "Dockerfile",
             "--output", "type=docker,dest=image.tar", repo],
            cwd=work, check=True,
        )
        shutil.copy(server / "compose.orange-pi.yaml", work)
        shutil.copy(scripts / "activate-sync.sh", work)
        subprocess.run([*ssh, f"mkdir -p '{root}' && mkdir -m 700 '{stage}'"], check=True)
        try:
            subprocess.run(
                ["scp", *options, "image.tar", "compose.orange-pi.yaml", "activate-sync.sh", f"{host}:{stage}/"],
                cwd=work, check=True,
            )
            subprocess.run([*ssh, f"cd '{stage}' && bash activate-sync.sh"], check=True)
        finally:
            subprocess.run([*ssh, f"rm -rf -- '{stage}'"], check=True)


if __name__ == "__main__":
    try:
        deploy()
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
