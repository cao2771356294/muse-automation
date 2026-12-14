<div align="center">

# muse 自动化

**用于 muse 自动化任务的开源脚本合集**

</div>

---

## 项目一览

| 项目 | 用途 | 使用说明 |
| --- | --- | --- |
| [**oracle-a1-retry**](oracle-a1-retry/) | Oracle Cloud Always Free Ampere A1 抢机：挂机轮询创建 2 OCPU / 12 GB / 150 GB 免费实例，确认进入 `RUNNING` 后自动停止 | [详细使用说明](oracle-a1-retry/README.md) |

### oracle-a1-retry 使用说明包含

- ✅ 挂机服务器准备与 OCI CLI 安装
- ✅ Oracle API 密钥、VCN / 子网准备（控制台点哪里写清楚了）
- ✅ `.env` 每个配置项填什么
- ✅ 配额验证、直接运行与 systemd 挂机两种跑法
- ✅ 抢到后 SSH 登录、放行端口、绑域名
- ✅ Always Free 与已升级付费（Pay As You Go）账号的费用提醒
- ✅ 常见报错排查表、安全提醒

---

## 仓库结构

一个项目一个文件夹，后续新项目都按这个结构放：

```text
muse-automation/
├── README.md            # 本文件：项目一览
├── docs/                # 仓库文档（如何新增项目）
├── _template/           # 新项目模板（复制改名即可）
└── oracle-a1-retry/     # 甲骨文 A1 抢机脚本
```

新增项目看 [docs/add-new-project.md](docs/add-new-project.md)，每个项目必须附详细使用说明。

---

## License

MIT
