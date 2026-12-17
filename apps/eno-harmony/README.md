# Cindy Harmony

HarmonyOS 7.0 / API 26+ 原生客户端，使用 ArkUI + ArkTS。本文供首次进入工程时阅读；开发前从[开发指南](项目鸿蒙端开发指南.md)开始，按[文档索引](docs/README.md)进入专题。

任务执行、工作目录、CLI、MCP 与插件运行在电脑端，鸿蒙通过 Device Link 控制电脑；厂商信息也必须经电脑端获取，不在手机直连厂商。

- 工程与工具：[开发指南](项目鸿蒙端开发指南.md)（command-line-tools、DevEco CLI、hvigorw、签名安装、日志）。
- 功能入口：[架构与代码地图](docs/architecture.md)。
- 用户可见行为：[Mobile 对齐](docs/mobile-alignment.md)；有意差异见[决策记录](docs/decision-log.md)。
- 交付：[验证清单](docs/verification-plan.md)；分版本范围和证据留在[版本资料](docs/version/README.md)。

本目录原名 `apps/harmony`，自 v1.6.2 起改为 `apps/eno-harmony`，原名留给上游官方鸿蒙端，见 [D-017](docs/decision-log.md#d-017工程目录改名为-appseno-harmony)。

开发和验证范围限 `apps/eno-harmony`。安装只用现有签名生成的 signed HAP；签名错误停止交由用户处理，禁止 unsigned 覆盖、卸载绕过、清数据或重置模拟器。

### 语音输入离线测试

从本目录加载开发环境后，用 Node 24 运行托管 ASR 与录音状态机的模拟测试。前者使用 Node zlib 生成独立的 gzip 对照帧，后者用模块替身模拟麦克风与延迟授权。

```sh
source "$HARMONY_ENV_SCRIPT"
GOFLAGS=-p=1 node --test scripts/hosted-asr.test.mjs scripts/voice-run.test.mjs
```

空音频结束帧的黄金字节用例已登记在 Hvigor LocalUnit 的 VoiceAsrFrame 测试组。
