<div align="center">

# Oracle Always Free A1 抢机脚本

**在挂机服务器上轮询创建免费 Ampere A1 实例，抢到自动停**

`2 OCPU` · `12 GB 内存` · `150 GB 启动盘` · `Ubuntu 24.04 ARM`

</div>

---

在任意一台 **24 小时在线**的 Linux 服务器上挂机，轮询创建 Oracle Cloud Always Free 的 Ampere A1 实例，抢到并确认实例进入 `RUNNING` 后自动停止。

> [!NOTE]
> **为什么需要脚本？**
> 免费 A1 经常报 `Out of host capacity`（没有容量），手动在控制台点基本抢不到。只能靠脚本定时重试，等有人释放机器、容量空出来那一刻自动创建。快则几分钟，慢则一两天，纯看运气和区域热度。

### 一图看懂流程

| 步骤 | 做什么 | 在哪里做 |
| :---: | --- | --- |
| **1** | 创建 API 密钥、VCN / 子网 | Oracle 控制台 |
| **2** | 装 OCI CLI、放好配置和 SSH 密钥 | 挂机服务器 |
| **3** | 填写 `.env` 配置 | 挂机服务器 |
| **4** | 验证配额 → 开抢（systemd 挂机） | 挂机服务器 |
| **5** | 抢到后 SSH 登录、绑域名（可选） | 新机器 |

本说明按上面的顺序写：**先准备什么 → 控制台点哪里 → 配置填什么 → 怎么跑 → 抢到后做什么 → 出错怎么看**。照着做一遍即可，不需要懂编程。

---

## 目录

- [1. 你需要准备什么](#1-你需要准备什么)
- [2. 第一步：Oracle 控制台准备](#2-第一步oracle-控制台准备)
- [3. 第二步：挂机服务器准备](#3-第二步挂机服务器准备)
- [4. 第三步：填写 .env 配置](#4-第三步填写-env-配置)
- [5. 第四步：先验证，再开抢](#5-第四步先验证再开抢)
- [6. 抢到之后做什么](#6-抢到之后做什么)
- [7. 账号类型与费用提醒](#7-账号类型与费用提醒)
- [8. 常见报错排查](#8-常见报错排查)
- [9. 停止、删除与清理](#9-停止删除与清理)
- [10. 安全提醒](#10-安全提醒)

---

## 1. 你需要准备什么

| 东西 | 说明 |
|---|---|
| Oracle Cloud 账号 | Always Free 账号，或已升级付费（Pay As You Go）的账号都可以。免费机只能建在注册时选的 **home region（主区域）**，注册后改不了，所以先确认你的主区域是哪个 |
| 一台挂机服务器 | 任意能直连 Oracle API 的 Linux 机器：另一家云服务器、家里小主机、树莓派都行。要 24 小时在线，配置不用高，1 核 1G 足够。**不要用你自己的日常电脑挂**，关机/休眠就停了 |
| Python 3 | 挂机服务器上装 OCI CLI 用，Ubuntu 22.04 / 24.04 自带 |
| SSH 密钥对 | 登录新机器用。没有就在挂机服务器上生成（下面有命令），公钥给 Oracle，私钥自己留好 |

脚本特点：

- 只用 Oracle 官方 `oci` CLI，没有第三方请求、不外发数据、不下载未知文件
- 创建返回实例 OCID 后会**等待实例进入 `RUNNING`** 再确认成功，避免“创建了但 provisioning 失败”的假成功（这种失败实例会变成 `TERMINATED`，脚本会继续抢）
- 普通失败（没容量）默认 **90 秒**重试一次；被限流 `429` 自动等 **5 分钟**
- 认证失败 / 参数错误 / 配额超限这类配置错误会**直接退出**，不死循环刷接口
- 可用 systemd 挂机：服务器重启自动恢复，抢到自动停

---

## 2. 第一步：Oracle 控制台准备

登录 [Oracle Cloud 控制台](https://cloud.oracle.com/)，依次准备三样东西：**API 密钥、VCN/子网、区域和租户 ID**。

### 2.1 创建 API 密钥（让脚本能调用 Oracle 接口）

1. 点控制台右上角**头像** → **My profile（我的个人资料）**
2. 左侧找到 **API keys（API 密钥）** → **Add API key（添加 API 密钥）**
3. 选择 **Generate API key pair（生成 API 密钥对）** → **Download private key（下载私钥）**，把下载的 `.pem` 私钥文件保存好，**只会下载这一次**
4. 点 **Add（添加）**，页面会给出一段配置片段（Configuration file preview），长这样：

   ```ini
   [DEFAULT]
   user=ocid1.user.oc1..aaaaaaaaxxxx
   fingerprint=aa:bb:cc:...
   tenancy=ocid1.tenancy.oc1..aaaaaaaaxxxx
   region=ap-tokyo-1
   key_file=<path to your private keyfile>
   ```

5. 把这段内容和私钥文件传到挂机服务器上，放到 `~/.oci/` 目录（第 3 步细说）。其中 `region=` 就是你的主区域，记下来，后面填 `.env` 要用；`tenancy=` 就是租户 OCID，也记下来。

> [!WARNING]
> **API 私钥等同于账号密码**，谁拿到谁就能操作你的 Oracle 资源。不要发到群里、不要提交到 Git、不要发给任何人。

### 2.2 创建 VCN 和子网（新机器的网络）

如果你的账号里已经有带 Internet 的 VCN 和公开子网，可以跳过创建，直接复制子网 OCID。

1. 控制台左上角菜单 → **Networking（网络）** → **Virtual cloud networks**
2. 点 **Start VCN Wizard（启动 VCN 向导）** → 选 **Create VCN with Internet Connectivity（创建带 Internet 连接的 VCN）** → **Start VCN Wizard**
3. 名称随便填（例如 `vcn-main`），其他保持默认 → **Next** → **Create**
4. 创建完成后进入这个 VCN → 左侧 **Subnets（子网）** → 点那个**公开子网**（名称里一般带 `public`）
5. 复制页面上的子网 **OCID**（`ocid1.subnet.oc1...` 开头），后面填 `SUBNET_OCID` 用

### 2.3 确认区域和租户

- **REGION**：就是 2.1 配置片段里的 `region=`，例如东京 `ap-tokyo-1`、美东 `us-ashburn-1`、美西凤凰城 `us-phoenix-1`。**必须填主区域**，填其他区域建不了免费机。
- **TENANCY_OCID**：配置片段里的 `tenancy=`，也可以在头像 → **Tenancy** 页面复制。

---

## 3. 第二步：挂机服务器准备

SSH 登录你的挂机服务器（以下以 Ubuntu、普通用户为例，不要用 root 跑脚本）：

### 3.1 下载脚本

```bash
mkdir -p ~/oracle-a1-retry && cd ~/oracle-a1-retry
# 把本目录的 oci-a1-retry.sh、.env.example、oracle-a1-retry.service 传到这里
# 或者直接 git clone 本仓库后进入 oracle-a1-retry 目录
chmod +x oci-a1-retry.sh
```

### 3.2 安装 OCI CLI

```bash
python3 -m venv ~/oci-venv
~/oci-venv/bin/pip install oci-cli
export PATH=$HOME/oci-venv/bin:$PATH
oci --version
```

能输出版本号（例如 `3.x.x`）就是装好了。脚本会自动把 `~/oci-venv/bin` 加进 PATH，systemd 里跑也不用手动 export。

### 3.3 放好 OCI 配置和 API 私钥

```bash
mkdir -p ~/.oci
nano ~/.oci/config
```

把 2.1 第 4 步的配置片段粘进去，并把最后一行 `key_file=` 改成私钥在挂机服务器上的实际路径，例如：

```ini
[DEFAULT]
user=ocid1.user.oc1..aaaaaaaaxxxx
fingerprint=aa:bb:cc:...
tenancy=ocid1.tenancy.oc1..aaaaaaaaxxxx
region=ap-tokyo-1
key_file=/home/ubuntu/.oci/oci_api_key.pem
```

然后把下载的 API 私钥传到 `~/.oci/oci_api_key.pem`，并收紧权限：

```bash
chmod 600 ~/.oci/config ~/.oci/oci_api_key.pem
```

### 3.4 生成 SSH 密钥（登录新机器用）

```bash
[ -f ~/.ssh/id_ed25519.pub ] || ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519
ls -la ~/.ssh/id_ed25519*
```

- `id_ed25519` 是**私钥**，自己留好，不要外发；抢到机器后用它登录
- `id_ed25519.pub` 是**公钥**，脚本创建实例时会自动传给 Oracle

---

## 4. 第三步：填写 .env 配置

```bash
cd ~/oracle-a1-retry
cp .env.example .env
nano .env
```

逐项说明：

| 配置项 | 填什么 | 示例 / 默认 |
|---|---|---|
| `REGION` | 主区域，2.1 配置片段里的 `region=` | `ap-tokyo-1` |
| `TENANCY_OCID` | 租户 OCID，配置片段里的 `tenancy=` | `ocid1.tenancy.oc1..aaaa...` |
| `COMPARTMENT_ID` | 一般就填和 `TENANCY_OCID` 一样的值 | 同上 |
| `SUBNET_OCID` | 2.2 复制的公开子网 OCID | `ocid1.subnet.oc1..aaaa...` |
| `IMAGE_OCID` | 系统镜像。**留空**脚本会自动找最新的 Ubuntu 24.04 ARM 镜像，一般不用填 | 空 |
| `SSH_PUBKEY_FILE` | SSH 公钥路径 | `/home/ubuntu/.ssh/id_ed25519.pub` |
| `DISPLAY_NAME` | 新机器在控制台显示的名字，随便起 | `a1-free` |
| `OCPUS` | CPU 核数。免费上限 2，**别改大** | `2` |
| `MEMORY_GB` | 内存 GB。免费上限 12，**别改大** | `12` |
| `BOOT_GB` | 启动盘 GB。免费存储总量 200 GB（含所有启动盘+块存储），150 是留了余量 | `150` |
| `SLEEP_SEC` | 每次失败后等几秒再试。建议 60–120，太快容易触发 429 限流 | `90` |

填完保存。`.env` 里有 OCID，**不要提交到 Git、不要发给别人**（本仓库 `.gitignore` 已默认忽略它）。

---

## 5. 第四步：先验证，再开抢

### 5.1 验证 API 配置能不能通

```bash
export PATH=$HOME/oci-venv/bin:$PATH
oci iam availability-domain list --compartment-id <你的TENANCY_OCID>
```

能列出可用区（例如 `WSoB:AP-TOKYO-1-AD-1`）说明 API 密钥和配置没问题。如果报 `NotAuthenticated`，回头检查 `~/.oci/config` 里的 user / fingerprint / tenancy / key_file 是否对得上，私钥文件路径和权限对不对。

### 5.2 验证 A1 配额

```bash
oci limits resource-availability get \
  --compartment-id <你的TENANCY_OCID> \
  --service-name compute \
  --limit-name standard-a1-core-count \
  --availability-domain <上一步列出的可用区名>
```

看返回的 `available`（可用）和 `used`（已用）：

- `available` 大于 0：可以抢
- `available` 是 0：说明已有 A1 实例占满了免费额度，先去控制台把旧实例终止（Terminate）再跑脚本，不然抢多少次都不会成功

### 5.3 开抢：两种跑法选一种

**跑法 A：直接跑（适合先试一下）**

```bash
cd ~/oracle-a1-retry
./oci-a1-retry.sh
```

终端会实时打印第几次尝试、报错原因。关掉终端脚本就停了，所以长期挂机请用跑法 B。

**跑法 B：systemd 挂机（推荐，关终端 / 重启都不怕）**

先打开 `oracle-a1-retry.service`，把里面的 `User`、`WorkingDirectory`、`ExecStart` 改成你的用户名和实际路径（默认是 `ubuntu` 用户、`/home/ubuntu/oracle-a1-retry`，一致就不用改），然后：

```bash
sudo cp oracle-a1-retry.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now oracle-a1-retry
```

看运行状态和日志：

```bash
systemctl status oracle-a1-retry
journalctl -u oracle-a1-retry -f
# 或者看脚本自己的日志文件
tail -f ~/oracle-a1-retry/a1-retry.log
```

日志里反复出现 `Out of host capacity` 是**正常**的，意思就是还没抢到，挂着等就行。抢到后脚本会自己退出，systemd 服务也会停（不会重复创建第二台）。

---

## 6. 抢到之后做什么

1. 脚本日志出现 `抢到了! 实例已 RUNNING`，同目录下会生成 `a1-retry.ok`（里面是实例 OCID）和 `a1-retry.success.json`（创建接口的完整返回）。
2. 去 Oracle 控制台 → **Compute** → **Instances**，点开新实例，复制它的**公网 IP（Public IP）**。
3. 用挂机服务器上那把 SSH 私钥登录新机器：

   ```bash
   ssh -i ~/.ssh/id_ed25519 ubuntu@<公网IP>
   ```

   第一次登录会问是否信任主机指纹，输 `yes`。用户名是 `ubuntu`（Ubuntu 镜像默认用户）。
4. 建议把私钥备份一份到你自己的电脑上，这样以后不用绕挂机服务器也能直接登录。私钥不要外发。
5. 如果要跑网站，还需要放行端口：控制台 → 实例 → 子网 → **Security Lists** → 添加入站规则，放行 TCP `80`、`443`（来源 `0.0.0.0/0`）；机器内部如果开了防火墙（ufw/iptables）也要放行。然后装 Nginx/Caddy 并申请 HTTPS 证书。
6. 如果要绑域名：在你的域名服务商处添加一条 **A 记录**指向公网 IP，`www` 可以用 CNAME 指向根域名。注意默认公网 IP 是**临时 IP**，实例终止/重建后会变，域名解析要跟着改；想固定 IP 可以在控制台把临时 IP 换成**预留 IP（Reserved Public IP）**，免费额度内最多预留 2 个，重启/重建都不变。

---

## 7. 账号类型与费用提醒

- **Always Free 账号**和**已升级付费（Pay As You Go）的账号**都能用本脚本。
- 脚本默认的 2 OCPU / 12 GB / 150 GB 启动盘在 Always Free 额度内，付费账号在这个范围内也不收费。
- 但付费账号超额是真扣钱的：A1 总量超过 2 OCPU / 12 GB、启动+块存储总量超过 200 GB、或出站流量超过每月 10 TB，超出部分会按量计费。别随手把 `OCPUS` / `MEMORY_GB` / `BOOT_GB` 改大，也别忘了删掉失败实例残留的启动盘（见第 9 节）。
- 建议在控制台 **Billing → Cost Analysis** 里定期看一眼，并设置预算告警（**Billing → Budgets**），确认一直是 0。发现有费用先看是哪个资源产生的，再决定删不删。

---

## 8. 常见报错排查

| 日志里看到 | 意思 | 怎么办 |
|---|---|---|
| `Out of host capacity` | 没容量，最常见的正常报错 | 什么都不用做，挂着等。热门区域可能等一两天 |
| `TooManyRequests` / `429` | 请求太频繁被限流 | 脚本会自动等 5 分钟。别把 `SLEEP_SEC` 改太小 |
| `NotAuthenticated` | API 密钥/配置不对 | 检查 `~/.oci/config` 的 user、fingerprint、tenancy、region、key_file 路径；私钥权限 `chmod 600`；确认 API 密钥在控制台没被删 |
| `InvalidParameter` / `BadRequest` | 参数错误，例如子网 OCID 填错、区域不对 | 核对 `.env` 里 `REGION` 是主区域、`SUBNET_OCID` 是公开子网、规格没改大 |
| `LimitExceeded` | 配额超限 | 已有实例占满额度，或规格超过免费上限。删旧实例 / 改回 2 核 12G |
| 实例创建后变成 `TERMINATED` | provisioning 失败的假成功 | 脚本会自动继续抢，不用管。如果反复出现，检查镜像和子网配置 |
| `找不到 SSH 公钥` | `SSH_PUBKEY_FILE` 路径不对 | 按 3.4 生成密钥，或把 `.env` 里的路径改对 |
| 抢到了但 SSH 连不上（超时） | 安全列表没放行 22，或机器还没完全启动 | 等几分钟再试；检查 Security Lists 入站规则有 TCP 22；确认用的是正确的私钥和 `ubuntu` 用户 |
| 脚本一启动就退出 | 配置缺失 | 看终端第一行报错，缺哪个变量就回 `.env` 补哪个 |

---

## 9. 停止、删除与清理

**停止抢机：**

```bash
# systemd 跑法
sudo systemctl disable --now oracle-a1-retry
# 直接跑法：在终端按 Ctrl+C
```

**删除抢到的实例（不要了的时候）：**
控制台 → Compute → Instances → 实例右侧菜单 → **Terminate**。终止时注意勾选/确认是否**同时删除启动盘（boot volume）**，不删的话启动盘会继续占免费存储额度，付费账号还可能计费。

**清理残留启动盘：**
控制台 → Storage → **Boot Volumes**，状态不是在用、确认不要的启动盘可以删除。免费存储总量只有 200 GB，残留的 150 GB 启动盘会让你下次抢机时超额。

**不用脚本了：**
删掉挂机服务器上的 `~/oracle-a1-retry` 目录和 `~/.oci/` 配置即可；如果 API 密钥也不再用，去控制台 My profile → API keys 里把那把密钥删掉。

---

## 10. 安全提醒

- `.env`、`~/.oci/` 里的 API 私钥、SSH 私钥都不要提交到 Git、不要发给别人、不要发到群里
- 本仓库的 `.gitignore` 已默认忽略 `.env`、`*.pem`、私钥、日志和成功标记文件，但提交前还是自己检查一遍 `git status`
- 脚本只调用 `oci iam` / `oci limits` / `oci compute` 官方命令，不监听端口、不新建用户、不外发数据；全文 100 多行，可以自己通读一遍再跑
- 挂机服务器本身也要保护好：它上面有能操作你 Oracle 账号的 API 私钥

---

## License

MIT
