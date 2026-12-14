# muse 自动化

用于 muse 自动化任务的开源脚本合集。

## 项目

### [oracle-a1-retry](oracle-a1-retry/)

Oracle Cloud Always Free Ampere A1 抢机脚本：在一台 24 小时在线的 Linux 服务器上挂机，轮询创建 2 OCPU / 12 GB / 150 GB 的免费 A1 实例，确认进入 `RUNNING` 后自动停止。

**使用说明见 [oracle-a1-retry/README.md](oracle-a1-retry/README.md)**，包含：

- 挂机服务器准备与 OCI CLI 安装
- Oracle API 密钥、VCN / 子网准备
- `.env` 配置填写
- 配额验证
- 直接运行与 systemd 挂机两种跑法
- 抢到后 SSH 登录
- Always Free 与已升级付费（Pay As You Go）账号的费用提醒
- 安全提醒（密钥不要提交到 Git）

## License

MIT
