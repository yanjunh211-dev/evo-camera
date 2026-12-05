#!/usr/bin/env python3
"""检查 L10n.swift 里同一种语言有没有重复的键。
Swift 字典字面量里有重复键会让 App 一打开就崩溃，编译器不会报错，所以在 CI 里先查一遍。"""
import re, sys

src = open(sys.argv[1], encoding="utf-8").read()
bad = False
for name, body in re.findall(r"static let (\w+): \[String: String\] = \[(.*?)\n    \]", src, re.S):
    keys = re.findall(r'"([^"\\]+)"\s*:', body)
    dups = sorted({k for k in keys if keys.count(k) > 1})
    if dups:
        bad = True
        print(f"::error file=ios/EvoCamera/Localization/L10n.swift::{name} 有重复的键（会导致启动崩溃）: {', '.join(dups)}")
print("L10n 检查完成" if not bad else "")
sys.exit(1 if bad else 0)
