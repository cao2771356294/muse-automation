# 如何新增一个项目

这个仓库用来放多个 muse 自动化项目，**一个项目一个文件夹**，互不干扰。

## 仓库结构

```text
muse-automation/
├── README.md              # 仓库首页：项目一览表，新增项目后在这里加一行
├── LICENSE                # MIT 许可证（全仓库共用）
├── .gitignore             # 全仓库忽略规则（密钥、日志等）
├── docs/
│   └── add-new-project.md # 本文件
├── _template/             # 新项目模板，复制它改名即可
│   └── README.md
└── oracle-a1-retry/       # 已有项目示例
    ├── README.md          # 使用说明（必填，写详细）
    ├── oci-a1-retry.sh
    ├── oracle-a1-retry.service
    └── .env.example
```

## 新增步骤

1. **建文件夹**：在仓库根目录新建一个文件夹，名字用英文小写加连字符，例如 `my-new-project/`。不要用中文，GitHub 会把中文去掉。
2. **放代码**：把脚本/代码放进这个文件夹。密钥、`.env`、日志不要放进来。
3. **写使用说明**：复制 [`_template/README.md`](../_template/README.md) 到新文件夹，改成这个项目的说明。**使用说明必填，而且要写详细**：准备什么、配置填什么、怎么跑、出错怎么看，参考 [`oracle-a1-retry/README.md`](../oracle-a1-retry/README.md) 的写法。
4. **更新首页**：在根目录 [`README.md`](../README.md) 的「项目一览」表里加一行：项目名（链接到文件夹）、用途、使用说明链接。
5. **检查再提交**：提交前看一遍 `git status`，确认没有 `.env`、`*.pem`、私钥、个人 OCID/IP 等敏感信息。

## 命名约定

| 项目 | 约定 | 示例 |
| --- | --- | --- |
| 文件夹名 | 英文小写 + 连字符 | `oracle-a1-retry` |
| 使用说明 | 固定叫 `README.md`，放在项目文件夹里 | `oracle-a1-retry/README.md` |
| 配置示例 | 固定叫 `.env.example`，只写占位符，不写真实值 | `oracle-a1-retry/.env.example` |
| 脚本名 | 说清用途，带扩展名 | `oci-a1-retry.sh` |
