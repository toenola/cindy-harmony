# 鸿蒙插件视图与安全拒绝状态

在 apps/eno-harmony 运行以下命令重新生成 core/plugin-view/view.js 和 core/messages/portable/safety.js。产物随源码提交，正常 Hvigor 编译无需 npm 安装。

```sh
npm install --prefix .cache/view --no-save --ignore-scripts esbuild@0.28.2 pako@2.1.0 @noble/hashes@1.8.0 parse5@7.3.0
node native/plugin-view/build.mjs
```

视图复用 Mobile 的 mobileViewPackage、Device Link 的 ViewPackageCache，以及共享的 McpAppController、mcpAppSandboxDocument 和 withHostAppSdk。脚本为 SDK URL 解析引入鸿蒙的 URL 对象。修改 TypeScript 入口后同步检查 ArkTS 使用的声明。

包读取复用当前电脑已建立的非共享 Device Link。视图实例拥有独立的内存资源表和两枚随机 HTTPS 域名。代理页只向自己的插件 iframe 传递 JSON-RPC，ArkWeb 侧只注册 postMessage，收到的信封还须通过本次实例密钥和链路检查。所有资源均由应用拦截，外网、文件、弹窗和系统权限关闭。页面退到后台、卡片离屏、失去权限或切换链路都会关掉视图。插件代码和 SDK 不落盘，页面与 SDK 的复用由共享的 McpAppSdkCache 在内存中按账号和执行电脑隔离；落盘的只有卡片高度。

安全策略拒绝的识别与状态转移复用 errorRedaction 和 safetyRefusalUiState。模型名称归一化对齐 Mobile hostModelGroups.ts 中的 canonicalSafetyModelId。更新该函数时同步检查 safety.ts。
