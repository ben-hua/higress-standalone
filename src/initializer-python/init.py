#!/usr/bin/env python3

import os
import secrets
import string
import sys
import time
from pathlib import Path
from urllib.parse import urlparse

import requests
from nacos import NacosClient


VOLUMES_ROOT = Path("/mnt/volumes")


def log(message: str) -> None:
    print(message, flush=True)


def env(name: str, default: str = "") -> str:
    return os.environ.get(name, default)


def http_request(method: str, url: str, **kwargs):
    try:
        resp = requests.request(method, url, timeout=3, **kwargs)
        return resp.status_code, resp.text, resp
    except requests.RequestException as exc:
        return 0, str(exc), None


def ensure_dir(path: Path) -> None:
    path.mkdir(parents=True, exist_ok=True)


def random_key(length: int = 32) -> str:
    chars = string.ascii_letters + string.digits + string.punctuation
    return "".join(secrets.choice(chars) for _ in range(length))


def initialize_config_storage():
    config_storage = env("CONFIG_STORAGE", "nacos")
    if config_storage == "nacos":
        initialize_nacos()
    elif config_storage == "file":
        initialize_config_dir()
    else:
        log(f"Unsupported storage type: {config_storage}")


def build_nacos_client(nacos_server_url: str, namespace_id: str, username: str, password: str, access_key: str, secret_key: str) -> NacosClient:
    parsed = urlparse(nacos_server_url)
    host = parsed.hostname or ""
    if not host:
        log("NACOS_SERVER_URL host is empty. Initialization failed.")
        sys.exit(1)
    if parsed.port is not None:
        port = parsed.port
    elif parsed.scheme == "https":
        port = 443
    else:
        port = 80
    server_address = f"{host}:{port}"

    if access_key and secret_key:
        return NacosClient(
            server_address,
            namespace=namespace_id,
            access_key=access_key,
            secret_key=secret_key,
        )
    if username and password:
        return NacosClient(
            server_address,
            namespace=namespace_id,
            username=username,
            password=password,
        )
    return NacosClient(server_address, namespace=namespace_id)


def namespace_exists(namespaces, target: str) -> bool:
    if not target:
        return False
    if isinstance(namespaces, dict):
        data = namespaces.get("data") or namespaces.get("namespaceList") or namespaces.get("namespaces")
        if isinstance(data, list):
            for item in data:
                if isinstance(item, dict):
                    if item.get("namespace") == target or item.get("namespaceId") == target:
                        return True
        return False
    if isinstance(namespaces, list):
        for item in namespaces:
            if isinstance(item, dict):
                if item.get("namespace") == target or item.get("namespaceId") == target:
                    return True
            elif item == target:
                return True
        return False
    if isinstance(namespaces, str):
        return f"\"namespace\":\"{target}\"" in namespaces
    return False


def initialize_nacos():
    nacos_server_url = env("NACOS_SERVER_URL", "").rstrip("/")
    nacos_ns = env("NACOS_NS", "")
    nacos_username = env("NACOS_USERNAME", "")
    nacos_password = env("NACOS_PASSWORD", "")
    nacos_access_key = env("NACOS_ACCESS_KEY", "")
    nacos_secret_key = env("NACOS_SECRET_KEY", "")
    nacos_use_random_key = env("NACOS_USE_RANDOM_DATA_ENC_KEY", "")
    compose_profiles = env("COMPOSE_PROFILES", "")

    if not nacos_server_url:
        log("NACOS_SERVER_URL is empty. Initialization failed.")
        sys.exit(1)

    nacos_ready = False
    max_wait_time = 180

    for i in range(max_wait_time):
        health_check_url = f"{nacos_server_url}/v1/console/health/readiness"
        status_code, body, _ = http_request("GET", health_check_url)
        if status_code in (404, 410) and "No endpoint" in body:
            v3_health_check_url = f"{nacos_server_url}/v3/admin/core/state"
            v3_status_code, _, _ = http_request("GET", v3_health_check_url)
            if v3_status_code != 200:
                log(
                    "Unexpected Nacos health check result:\n"
                    f"- Got {status_code} from {health_check_url}\n"
                    f"- Got {v3_status_code} from {v3_health_check_url}"
                )
                continue
            nacos_ready = True
            nacos_api_version = 3
            break
        if status_code == 200:
            nacos_ready = True
            break
        if i % 5 == 0 and compose_profiles != "nacos":
            log(f"{health_check_url} returns {status_code}")
        log("Waiting for Nacos to get ready...")
        time.sleep(1)

    if not nacos_ready:
        log(f"Nacos server doesn't get ready within {max_wait_time} seconds. Initialization failed.")
        sys.exit(1)

    log("Nacos is ready.")
    log("Initializing Nacos server...")

    nacos_client = build_nacos_client(
        nacos_server_url,
        nacos_ns,
        nacos_username,
        nacos_password,
        nacos_access_key,
        nacos_secret_key,
    )

    try:
        namespaces = nacos_client.get_namespace()
    except Exception as exc:
        log(f"  Getting namespaces from Nacos failed: {exc}")
        sys.exit(1)

    if namespace_exists(namespaces, nacos_ns):
        log(f"  Namespace {nacos_ns} already exists in Nacos.")
    else:
        log(f"  Creating namespace {nacos_ns}...")
        try:
            nacos_client.add_namespace(nacos_ns, nacos_ns)
        except Exception as exc:
            log(f"  Creating namespace {nacos_ns} in nacos failed: {exc}")
            sys.exit(1)

    if nacos_use_random_key == "N":
        log("  Fixed data encryption key is used. Skip config overwriting check.")
        return

    log(f"  Checking existed configs in namespace {nacos_ns}...")
    try:
        config_value = nacos_client.get_config("secrets.__names__", "DEFAULT_GROUP")
    except Exception as exc:
        log(f"  Checking existed configs in nacos namespace {nacos_ns} failed: {exc}")
        sys.exit(1)
    if config_value:
        log(f"  ERROR: Higress configs are found in nacos namespace {nacos_ns}.")
        log("")
        log("  Using a random data encyption key in a configured nacos namespace is incorrect, and will cause Higress unable to start.")
        log("  You can:")
        log(f"  1. Remove all the configurations in nacos namespace {nacos_ns} and try again.")
        log("  2. Install Higress to another nacos namespace.")
        log("  3. Specify the same data encryption key generated/used in the previous installation.")
        sys.exit(1)
    log(f"  No Higress config is found in nacos namespace {nacos_ns}.")


def initialize_config_dir():
    log("Initializing Config Directory...")
    file_root_dir = env("FILE_ROOT_DIR", "/opt/data")
    if not file_root_dir:
        log("  Config directory isn't specified.")
        sys.exit(1)
    ensure_dir(Path(file_root_dir))


def initialize_api_server():
    log("Initializing API server configurations...")
    api_dir = VOLUMES_ROOT / "api"
    ensure_dir(api_dir)

    key_file = api_dir / "nacos.key"
    if not key_file.exists():
        log("  Generating data encryption key...")
        data_key = env("NACOS_DATA_ENC_KEY", "")
        if not data_key:
            data_key = random_key(32)
        key_file.write_text(data_key, encoding="utf-8")
    else:
        log("  Data encryption key already exists.")


def initialize_controller():
    log("Initializing controller configurations...")
    controller_dir = VOLUMES_ROOT / "controller"
    ensure_dir(controller_dir)

    if env("CONFIG_STORAGE", "nacos") == "nacos":
        log_dir = controller_dir / "log" / "nacos"
        ensure_dir(log_dir)
        log_dir.chmod(0o777)


def main():
    initialize_config_storage()
    initialize_api_server()
    initialize_controller()


if __name__ == "__main__":
    main()
