# walabc/homeproxy — 维护分支说明

本分支（`walabc`）在上游 `immortalwrt/homeproxy` 的基础上，补齐了在
IPQ6000 + ImmortalWrt 25.12 + sing-box 1.12.25 上实测过的几处修复。

## 与上游的差异

| 提交 | 内容 | 说明 |
|---|---|---|
| `fix(init): apply DNS hijack only after sing-box is listening` | 启动顺序 | 原逻辑在 procd 拉起 core 之前就把 dnsmasq 指向 127.0.0.1:5333；core 起不来会整网断 DNS。改为后台 waiter 等端口就绪后再接管；失败不动 dnsmasq。 |
| `fix(subscription): honour hysteria2 port hopping (mport)` | 订阅解析 | 机场 hy2 链接里的 `mport=50000-53000` 之前被丢弃，节点只连固定端口 → 超时。现转成 sing-box 的 `server_ports: ["50000:53000"]`。 |
| `fix(subscription): honour allow_insecure while fetching subscriptions` | 订阅抓取 | `allow_insecure` 原来只作用于节点 TLS；面板用 IP + 不匹配证书时订阅根本拉不下来。现传给 wGET（`--no-check-certificate`）。 |
| `feat(ruleset): ship local geo rule-sets and prefer them at start-up` | 规则集 | 三个 `.srs` 随包附带；存在则用本地 `type: local`，否则回退远程；ujail 里挂载 `$HP_DIR/ruleset/`。 |
| `fix(subscription): skip TLS verification for hysteria2 nodes` | hy2 证书 | 服务端证书只有 CN 无 SAN，sing-box 校验必失败；homeproxy 不支持 pinning，hy2 一律 `tls_insecure=1`。 |

## 分支

- `master` — 与上游保持一致（仅用于发 PR）
- `walabc` — 上述全部修复（维护分支）
- `fix/dns-hijack-order` / `fix/hy2-mport` / `fix/subscription-allow-insecure` — 给上游的独立 PR 分支

## 同步上游

```sh
git fetch origin master
git checkout walabc
git merge origin/master
```
