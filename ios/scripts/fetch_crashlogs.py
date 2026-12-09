#!/usr/bin/env python3
"""从 App Store Connect 拿 TestFlight 测试员提交的崩溃日志（崩溃时点了 "Share" 的那些），打印出来。

环境变量：ASC_KEY_ID、ASC_ISSUER_ID、ASC_KEY_PATH。只用 Python 标准库 + openssl。
"""
import json, sys, urllib.error
from expire_old_builds import API, BUNDLE_ID, call, token


def main():
    tok = token()
    apps = call("GET", f"{API}/apps?filter[bundleId]={BUNDLE_ID}", tok)["data"]
    if not apps:
        print("没找到 App"); return
    app = apps[0]["id"]
    builds = call("GET", f"{API}/builds?filter[app]={app}&sort=-uploadedDate&limit=4", tok)["data"]
    for b in builds:
        a = b["attributes"]
        print("build", a.get("version"), a.get("processingState"), "uploaded", a.get("uploadedDate"), "expired", a.get("expired"),
              "encryption", a.get("usesNonExemptEncryption"))
        try:
            d = call("GET", f"{API}/builds/{b['id']}/buildBetaDetail", tok)["data"]["attributes"]
            print("   beta:", json.dumps(d, ensure_ascii=False))
            g = call("GET", f"{API}/builds/{b['id']}/betaGroups", tok)["data"]
            print("   groups:", [x["attributes"].get("name") for x in g])
        except urllib.error.HTTPError as e:
            print("   beta detail failed:", e.code)
    try:
        subs = call("GET", f"{API}/apps/{app}/betaFeedbackCrashSubmissions?limit=5&sort=-createdDate", tok)["data"]
    except urllib.error.HTTPError as e:
        print("读取崩溃提交失败:", e.code, e.read().decode()[:500]); return
    if not subs:
        print("还没有测试员提交的崩溃日志（崩溃时要点 Share）"); return
    for s in subs:
        a = s["attributes"]
        print("=" * 80)
        print(json.dumps({k: a.get(k) for k in ("createdDate", "buildBundleId", "deviceModel", "osVersion", "comment")}, ensure_ascii=False))
        try:
            log = call("GET", f"{API}/betaFeedbackCrashSubmissions/{s['id']}/crashLog", tok)["data"]["attributes"].get("logText", "")
            print(log[:20000])
        except urllib.error.HTTPError as e:
            print("读取日志失败:", e.code, e.read().decode()[:300])


if __name__ == "__main__":
    sys.path.insert(0, __file__.rsplit("/", 1)[0])
    main()
