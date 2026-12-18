#!/usr/bin/env python3
"""Polaris bootstrap and checks for the lab, standard library only.

  lab.py setup   create the catalog, the principal flink_svc, its roles and grants, the namespace; write output/flink_svc.env
  lab.py wait-finished N   wait until N Flink jobs are FINISHED, fail if one FAILED or after ~10 minutes
  lab.py cancel-running    cancel every RUNNING Flink job
  lab.py check   list the tables through the Polaris REST API and the data files in the bucket; exit 1 on failure

Settings come from the environment / .env (see .env.example); endpoints from output/endpoints.env when it exists
(written by start-containers.sh, where service names do not resolve). Defaults target the Compose topology from the host.
"""
import hashlib
import hmac
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

OUT = Path("output")
EXPECTED_TABLES = {"dim_customers", "dim_drivers", "fact_rides", "dim_enriched_rides", "agg_driver_stats", "agg_customer_stats"}


def load_settings() -> dict:
    values = {}
    for path in (Path(".env"), OUT / "endpoints.env"):
        if path.is_file():
            for line in path.read_text().splitlines():
                if line.strip() and not line.startswith("#") and "=" in line:
                    k, v = line.split("=", 1)
                    values[k.strip()] = v.strip()
    values.update(os.environ)
    defaults = {
        "S3_ACCESS_KEY": "admin", "S3_SECRET_KEY": "password", "S3_REGION": "us-east-1", "S3_BUCKET": "warehouse",
        "POLARIS_ROOT_ID": "root", "POLARIS_ROOT_SECRET": "s3cr3t", "POLARIS_CATALOG": "shop_catalog",
        "POLARIS_NAMESPACE": "shop", "POLARIS_HOST_URI": "http://localhost:8181", "S3_HOST_ENDPOINT": "http://localhost:9000",
        "S3_ENDPOINT": "http://object-store:9000",
    }
    for k, v in defaults.items():
        values.setdefault(k, v)
    return values


def call(method, url, token=None, body=None, form=None, ok=(200, 201, 204, 409)):
    data, headers = None, {}
    if body is not None:
        data, headers["Content-Type"] = json.dumps(body).encode(), "application/json"
    if form is not None:
        data, headers["Content-Type"] = urllib.parse.urlencode(form).encode(), "application/x-www-form-urlencoded"
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req) as resp:
            raw = resp.read()
            return resp.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as err:
        raw = err.read()
        if err.code in ok:
            return err.code, (json.loads(raw) if raw else {})
        sys.exit(f"{method} {url} -> {err.code}: {raw.decode()[:400]}")


def token(base, client_id, secret) -> str:
    _, body = call("POST", f"{base}/api/catalog/v1/oauth/tokens",
                   form={"grant_type": "client_credentials", "client_id": client_id, "client_secret": secret,
                         "scope": "PRINCIPAL_ROLE:ALL"})
    return body["access_token"]


def setup(s):
    base = s["POLARIS_HOST_URI"]
    mgmt = f"{base}/api/management/v1"
    root = token(base, s["POLARIS_ROOT_ID"], s["POLARIS_ROOT_SECRET"])
    catalog, principal, prole, crole = s["POLARIS_CATALOG"], "flink_svc", "flink_role", "flink_catalog_role"

    endpoint = s["S3_ENDPOINT"]  # also returned to clients in the table config, so Flink must be able to resolve it
    status, _ = call("POST", f"{mgmt}/catalogs", root, {"catalog": {
        "name": catalog, "type": "INTERNAL", "readOnly": False,
        "properties": {"default-base-location": f"s3://{s['S3_BUCKET']}/{catalog}"},
        "storageConfigInfo": {"storageType": "S3", "allowedLocations": [f"s3://{s['S3_BUCKET']}/"],
                              "endpoint": endpoint, "endpointInternal": endpoint,
                              "pathStyleAccess": True, "stsUnavailable": True}}})
    print(f"catalog {catalog}: {'exists' if status == 409 else 'created'}")

    status, body = call("POST", f"{mgmt}/principals", root, {"principal": {"name": principal}})
    if status == 409:
        _, body = call("POST", f"{mgmt}/principals/{principal}/reset", root, {})
    creds = body["credentials"]
    print(f"principal {principal}: {'credentials reset' if status == 409 else 'created'}")

    call("POST", f"{mgmt}/principal-roles", root, {"principalRole": {"name": prole}})
    call("PUT", f"{mgmt}/principals/{principal}/principal-roles", root, {"principalRole": {"name": prole}})
    call("POST", f"{mgmt}/catalogs/{catalog}/catalog-roles", root, {"catalogRole": {"name": crole}})
    call("PUT", f"{mgmt}/principal-roles/{prole}/catalog-roles/{catalog}", root, {"catalogRole": {"name": crole}})
    # Create namespaces, create and write tables, nothing on other catalogs and no management rights.
    call("PUT", f"{mgmt}/catalogs/{catalog}/catalog-roles/{crole}/grants", root,
         {"grant": {"type": "catalog", "privilege": "CATALOG_MANAGE_CONTENT"}})
    print(f"roles: {principal} -> {prole} -> {crole} with CATALOG_MANAGE_CONTENT on {catalog}")

    flink_token = token(base, creds["clientId"], creds["clientSecret"])
    ns = s["POLARIS_NAMESPACE"]
    status, _ = call("POST", f"{base}/api/catalog/v1/{catalog}/namespaces", flink_token, {"namespace": [ns], "properties": {}})
    print(f"namespace {ns}: {'exists' if status == 409 else 'created'}")

    OUT.mkdir(exist_ok=True)
    (OUT / "flink_svc.env").write_text(f"FLINK_CLIENT_ID={creds['clientId']}\nFLINK_CLIENT_SECRET={creds['clientSecret']}\n")
    print("wrote output/flink_svc.env")


def s3_list(s, prefix):
    """ListObjectsV2 with SigV4 (path style), returns the keys."""
    endpoint = urllib.parse.urlparse(s["S3_HOST_ENDPOINT"])
    now = datetime.now(timezone.utc)
    amz, day = now.strftime("%Y%m%dT%H%M%SZ"), now.strftime("%Y%m%d")
    query = f"list-type=2&prefix={urllib.parse.quote(prefix, safe='')}"
    path = f"/{s['S3_BUCKET']}"
    empty = hashlib.sha256(b"").hexdigest()
    canonical = f"GET\n{path}\n{query}\nhost:{endpoint.netloc}\nx-amz-content-sha256:{empty}\nx-amz-date:{amz}\n\n" \
                f"host;x-amz-content-sha256;x-amz-date\n{empty}"
    scope = f"{day}/{s['S3_REGION']}/s3/aws4_request"
    to_sign = f"AWS4-HMAC-SHA256\n{amz}\n{scope}\n{hashlib.sha256(canonical.encode()).hexdigest()}"
    key = ("AWS4" + s["S3_SECRET_KEY"]).encode()
    for part in (day, s["S3_REGION"], "s3", "aws4_request"):
        key = hmac.new(key, part.encode(), hashlib.sha256).digest()
    sig = hmac.new(key, to_sign.encode(), hashlib.sha256).hexdigest()
    auth = (f"AWS4-HMAC-SHA256 Credential={s['S3_ACCESS_KEY']}/{scope}, "
            f"SignedHeaders=host;x-amz-content-sha256;x-amz-date, Signature={sig}")
    req = urllib.request.Request(f"{s['S3_HOST_ENDPOINT']}{path}?{query}",
                                 headers={"x-amz-date": amz, "x-amz-content-sha256": empty, "Authorization": auth})
    with urllib.request.urlopen(req) as resp:
        return re.findall(r"<Key>([^<]+)</Key>", resp.read().decode())


def check(settings):
    base, catalog, ns = settings["POLARIS_HOST_URI"], settings["POLARIS_CATALOG"], settings["POLARIS_NAMESPACE"]
    env = dict(l.split("=", 1) for l in (OUT / "flink_svc.env").read_text().split())
    tok = token(base, env["FLINK_CLIENT_ID"], env["FLINK_CLIENT_SECRET"])
    _, body = call("GET", f"{base}/api/catalog/v1/{catalog}/namespaces/{ns}/tables", tok)
    found = {t["name"] for t in body.get("identifiers", [])}
    failed = False
    missing = EXPECTED_TABLES - found
    print(f"{'PASS' if not missing else 'FAIL'} polaris lists {len(found & EXPECTED_TABLES)}/{len(EXPECTED_TABLES)} tables"
          + (f" (missing {sorted(missing)})" if missing else ""))
    failed |= bool(missing)
    keys = s3_list(settings, f"{catalog}/")
    data = [k for k in keys if k.endswith(".parquet")]
    meta = [k for k in keys if k.endswith(".metadata.json")]
    ok = bool(data) and bool(meta)
    print(f"{'PASS' if ok else 'FAIL'} bucket holds {len(data)} parquet files and {len(meta)} metadata files")
    failed |= not ok
    sys.exit(1 if failed else 0)


def flink_jobs(s):
    _, body = call("GET", f"{s.get('FLINK_URI', 'http://localhost:8081')}/jobs/overview")
    return body["jobs"]


def wait_finished(s, n):
    import time
    for _ in range(120):
        jobs = flink_jobs(s)
        bad = [j["name"] for j in jobs if j["state"] in ("FAILED", "CANCELED")]
        if bad:
            sys.exit(f"jobs failed: {bad}")
        done = sum(j["state"] == "FINISHED" for j in jobs)
        if done >= n:
            print(f"{done} jobs finished")
            return
        time.sleep(5)
    sys.exit("timeout waiting for the jobs to finish")


def cancel_running(s):
    for j in flink_jobs(s):
        if j["state"] == "RUNNING":
            call("PATCH", f"{s.get('FLINK_URI', 'http://localhost:8081')}/jobs/{j['jid']}?mode=cancel", ok=(200, 202))
            print(f"cancelled {j['name']}")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    settings = load_settings()
    if cmd == "wait-finished":
        wait_finished(settings, int(sys.argv[2]))
    elif cmd in ("setup", "check", "cancel-running"):
        {"setup": setup, "check": check, "cancel-running": cancel_running}[cmd](settings)
    else:
        sys.exit(__doc__)
