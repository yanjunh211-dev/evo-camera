#!/usr/bin/env python3
"""让 TestFlight 里比当前更旧的版本过期（苹果不允许删除 build，只能“过期”，过期后测试员就看不到了）。

用法：expire_old_builds.py <当前 build 号>
环境变量：ASC_KEY_ID、ASC_ISSUER_ID、ASC_KEY_PATH（.p8 文件路径）
只用 Python 标准库 + 系统自带的 openssl，不需要装别的。
"""
import base64, json, os, subprocess, sys, time, urllib.request

BUNDLE_ID = "io.github.yanjunh211dev.evocamera"
API = "https://api.appstoreconnect.apple.com/v1"


def b64url(b: bytes) -> str:
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def der_to_raw(der: bytes) -> bytes:
    """openssl 给的 ECDSA 签名是 DER 格式，JWT（ES256）要 r||s 各 32 字节。"""
    i = 2 + (1 if der[1] & 0x80 else 0)
    out = b""
    for _ in range(2):
        assert der[i] == 0x02
        n = der[i + 1]
        v = der[i + 2:i + 2 + n].lstrip(b"\x00")
        out += v.rjust(32, b"\x00")
        i += 2 + n
    return out


def token() -> str:
    head = b64url(json.dumps({"alg": "ES256", "kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}).encode())
    now = int(time.time())
    body = b64url(json.dumps({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900,
                              "aud": "appstoreconnect-v1"}).encode())
    msg = f"{head}.{body}".encode()
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", os.environ["ASC_KEY_PATH"]],
                         input=msg, capture_output=True, check=True).stdout
    return f"{head}.{body}.{b64url(der_to_raw(der))}"


def call(method: str, url: str, tok: str, data=None):
    req = urllib.request.Request(url, method=method, headers={"Authorization": f"Bearer {tok}",
                                                              "Content-Type": "application/json"},
                                 data=json.dumps(data).encode() if data else None)
    with urllib.request.urlopen(req) as r:
        return json.load(r)


def main():
    current = int(sys.argv[1])
    tok = token()
    apps = call("GET", f"{API}/apps?filter[bundleId]={BUNDLE_ID}", tok)["data"]
    if not apps:
        print("没找到 App，跳过"); return
    # 先等新版本在苹果那边处理完、对测试员开放，再让旧版本过期（不然中间一段时间 TestFlight 里一个能装的都没有）
    app = apps[0]["id"]
    for _ in range(60):
        tok = token()
        cur = [b for b in call("GET", f"{API}/builds?filter[app]={app}&filter[version]={current}&limit=5", tok)["data"]]
        state = cur[0]["attributes"].get("processingState") if cur else "NOT_FOUND"
        beta = ""
        if cur:
            try:
                beta = call("GET", f"{API}/builds/{cur[0]['id']}/buildBetaDetail", tok)["data"]["attributes"].get("internalBuildState", "")
            except Exception:
                pass
        print(f"build {current}: {state} {beta}", flush=True)
        if state == "VALID" and beta == "IN_BETA_TESTING":
            print(f"BUILD_READY build {current} 已经可以在 TestFlight 安装")
            break
        if state in ("FAILED", "INVALID"):
            print("苹果处理失败，不过期旧版本"); return
        time.sleep(30)
    else:
        print("等了 30 分钟还没处理完，先不过期旧版本"); return
    builds = call("GET", f"{API}/builds?filter[app]={app}&filter[expired]=false&limit=200", tok)["data"]
    old = [b for b in builds if b["attributes"]["version"].isdigit() and int(b["attributes"]["version"]) < current]
    for b in old:
        call("PATCH", f"{API}/builds/{b['id']}", tok,
             {"data": {"type": "builds", "id": b["id"], "attributes": {"expired": True}}})
        print(f"已过期旧版本 build {b['attributes']['version']}")
    if not old:
        print("没有需要过期的旧版本")


if __name__ == "__main__":
    main()
