# Oracle Always Free A1 抢机脚本

在任意一台 24 小时在线的 Linux 服务器上挂机，轮询创建 Oracle Cloud Always Free 的 Ampere A1 实例（默认 2 OCPU / 12 GB / 150 GB 启动盘），抢到并确认实例进入 `RUNNING` 后自动停止。

> 为什么需要脚本：免费 A1 经常报 `Out of host capacity`，手动点基本抢不到，只能靠定时重试等容量释放。

## 特点

- 只用 Oracle 官方 `oci` CLI，没有第三方请求、不外发数据
- 创建返回 OCID 后会等待实例进入 `RUNNING`，避免“创建了但 provisioning 失败”的假成功
- `429` 限流自动等 5 分钟，普通失败默认 90 秒重试
- 认证 / 参数 / 配额类配置错误直接退出，不死循环
- 可用 systemd 挂机，重启自动恢复，抢到自动停

## 准备

### 1. 一台挂机服务器

任意能直连 Oracle API 的 Linux 服务器即可（云服务器、家里小主机都行），需要 Python 3。

```bash
mkdir -p ~/oracle-a1-retry && cd ~/oracle-a1-retry
python3 -m venv ~/oci-venv
~/oci-venv/bin/pip install oci-cli
[ -f ~/.ssh/id_ed25519.pub ] || ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519
chmod +x oci-a1-retry.sh
cp .env.example .env
nano .env
```

### 2. Oracle 控制台准备

1. **API 密钥**：头像 → My profile → API keys → Add API key，下载私钥，按页面给的 snippet 写好 `~/.oci/config`，私钥 `chmod 600`。
2. **VCN / 子网**：Networking → VCN 向导 → Create VCN with Internet Connectivity，建完进 Subnets 复制公开子网 OCID，填 `SUBNET_OCID`。
3. **REGION / TENANCY_OCID**：免费机只能建在注册时的 home region；Tenancy OCID 在头像 → Tenancy 里。

`.env` 主要填 `REGION`、`TENANCY_OCID`、`COMPARTMENT_ID`（一般等于 tenancy）、`SUBNET_OCID`。镜像留空会自动找最新的 Ubuntu 24.04 ARM 镜像。

### 3. 运行

先验配额（`available` 不为 0 才有意义）：

```bash
export PATH=$HOME/oci-venv/bin:$PATH
oci limits resource-availability get \
  --compartment-id <TENANCY_OCID> \
  --service-name compute \
  --limit-name standard-a1-core-count \
  --availability-domain <AD_NAME>
```

直接跑：

```bash
./oci-a1-retry.sh
```

或用 systemd 挂机（按你的用户名和路径改 `oracle-a1-retry.service` 里的 `User` / `WorkingDirectory` / `ExecStart`）：

```bash
sudo cp oracle-a1-retry.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now oracle-a1-retry
journalctl -u oracle-a1-retry -f
# 或
tail -f ~/oracle-a1-retry/a1-retry.log
```

抢到后 `a1-retry.ok` 里是实例 OCID，去控制台看公网 IP，用你生成的那把 SSH 私钥登录：

```bash
ssh -i ~/.ssh/id_ed25519 ubuntu@<PUBLIC_IP>
```

## 配置项

见 [.env.example](.env.example)。默认规格 `OCPUS=2`、`MEMORY_GB=12`、`BOOT_GB=150`，在 Always Free 额度内（A1 总量 2 OCPU / 12 GB，启动+块存储总量 200 GB）。改大可能产生费用或直接被配额拒绝。

重试间隔默认 `SLEEP_SEC=90`，建议 60–120 秒，太快容易触发 429。

## 账号类型与费用提醒

- **Always Free 账号**和**已升级付费（Pay As You Go）的账号**都能用本脚本。
- 脚本默认的 2 OCPU / 12 GB / 150 GB 启动盘在 Always Free 额度内，付费账号在这个范围内也不收费。
- 但付费账号超额是真扣钱的：A1 总量超过 2 OCPU / 12 GB、启动+块存储总量超过 200 GB、或出站流量超过每月 10 TB，超出部分会按量计费。别随手把 `OCPUS` / `MEMORY_GB` / `BOOT_GB` 改大，也别忘了删掉失败实例残留的启动盘。
- 建议在控制台 Billing → Cost Analysis 里定期看一眼，并设置预算告警（Budgets），确认一直是 0。

## 安全提醒

- `.env`、`~/.oci/`、SSH 私钥都不要提交到 Git、不要发给别人
- 本仓库的 `.gitignore` 已默认忽略 `.env`、`*.pem`、日志和成功标记文件
- 脚本只调用 `oci iam` / `oci limits` / `oci compute` 官方命令

## License

MIT
