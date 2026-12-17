# Cindy 鸿蒙任务推送

用于一键部署的 Linux 自建中转，使用其 Node 24.22.1 和 systemd。服务仅监听本机回环地址，部署文件独立于中转安装目录。卸载中转前请先回退推送服务，因为它使用中转的 Node。

## 数据边界

中转以 Bearer 鉴权向本机 POST /notify。只有 provider 为 bridge 时才解密，其余（包括 APNs）直接返回 204。出口打开后，同一中转上的 iPhone 会显示推送已登记，但和打开前一样收不到任务推送。中转认证发送设备。小服务没有发送设备证书，不验证封包末尾的 Ed25519 签名。它校验 GCM、内外层网络与收发设备及五分钟有效期。用户自己的小服务可见华为令牌、通知专用私钥和通知内容，华为收到令牌、标题、正文及点击数据。请只填写自己控制的服务公钥。中转进程只需读取 Bearer，不能读取小服务私钥和华为凭据。密钥与凭据请保存在仓库外。

登记 token 是 base64url 编码的版本字节 1、临时 X25519 公钥（32 字节）、随机 nonce（12 字节）、密文和 16 字节认证标签。共享密钥经 HKDF-SHA256 派生 32 字节，盐为 nonce，用途为 `cindy-harmony/push-registration/1`。AES-256-GCM 使用前 45 字节为 AAD，明文是含 token 和 secret 的 UTF-8 JSON。手机私钥只用于通知。相同手机和通知 ID 在有效期内共享同一发送结果，进程重启会清空去重记录。失败返回 502，不自行重发。

## 安装

在主机上以 root 进入已上传的 push-bridge 目录。先在华为 API Console 为应用所属项目创建 Push Kit 服务账号，将下载的 JSON 安全放在仓库外。以下命令会询问该文件的绝对路径。保持默认测试模式也会向真实手机发消息，健康检查不发。接入出口会重启中转，请选维护时间。

```sh
set -eu
node=/opt/cindy-relay/node/bin/node
dir=/etc/cindy-harmony-push
app=/opt/cindy-harmony-push
user=cindy-harmony-push
"$node" -v
id cindy-relay
id "$user" >/dev/null 2>&1 || useradd --system --user-group --no-create-home --shell /usr/sbin/nologin "$user"
install -d -m 755 "$app"
install -m 644 bridge.mjs "$app/"
install -d -m 711 "$dir"
"$node" "$app/bridge.mjs" init "$dir"
chown "$user" "$dir/bridge.pem"
chown "$user":cindy-relay "$dir/bearer"
chmod 640 "$dir/bearer"
printf '华为服务账号 JSON 路径 > '
read -r account
install -m 600 -o "$user" "$account" "$dir/huawei.json"
cat > "$dir/config.json" <<'JSON'
{
  "port": 18462,
  "bearerFile": "/etc/cindy-harmony-push/bearer",
  "privateKeyFile": "/etc/cindy-harmony-push/bridge.pem",
  "accountFile": "/etc/cindy-harmony-push/huawei.json",
  "category": "MARKETING",
  "testMessage": true
}
JSON
chown root:"$user" "$dir/config.json"
chmod 640 "$dir/config.json"
install -m 644 deploy/cindy-harmony-push.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now cindy-harmony-push
```

init 首次以 0600 创建密钥，再次运行只补缺失文件并打印同一公钥。安装后目录仅允许其他用户穿越，Bearer 属于推送用户并单独允许中转组读取。服务账号和私钥保持 0600。ProtectSystem=strict 允许只读访问。

## 验证并启用

```sh
set -eu
dir=/etc/cindy-harmony-push
runuser -u cindy-relay -- test -r "$dir/bearer"
runuser -u cindy-relay -- test ! -r "$dir/bridge.pem"
runuser -u cindy-relay -- test ! -r "$dir/huawei.json"
systemctl is-active cindy-harmony-push
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18462/health
install -D -m 644 deploy/cindy-agent-net.service.d/push.conf /etc/systemd/system/cindy-agent-net.service.d/push.conf
systemctl daemon-reload
systemctl restart cindy-agent-net
systemctl is-active cindy-agent-net
/opt/cindy-relay/node/bin/node /opt/cindy-harmony-push/bridge.mjs init "$dir"
```

健康检查应返回 204，只验证本地服务就绪。端口修改时同步修改 drop-in。手机连接该自建加密中转，在设置的任务通知中开启通知，填写最后一条命令输出的公钥并保存。公钥对应某一台中转的推送服务，手机不会按中转分别保存公钥，换中转后需改填新公钥，否则推送会失败。清空后保存即可取消登记。旧插件仍可复制令牌，避免同时开启两路以免重复通知。

华为 [服务账号令牌](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/push-jwt-token/) 使用 PS256，有效一小时。[通知消息](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/push-send-alert/) 按项目实际获批分类配置。未申请自分类时使用 MARKETING，正式消息受频控。[测试消息](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/push-scenariozed-api-request-param/) 每项目每日最多 1000 次，每次最多 10 个令牌。正式使用前按获批分类修改配置并把 testMessage 改为 false，重启小服务。[返回码](https://developer.huawei.com/consumer/en/doc/harmonyos-references/push-scenariozed-api-response/) 80000000 表示接口接收成功，不代表手机已展示。

本地开发在 apps/eno-harmony 执行 `sh native/push/build.sh` 更新客户端封装产物，执行 `node --test push-bridge/bridge.test.mjs` 使用真实中转封包和模拟华为接口，不需要真实凭据。

## 中转起不来时

启用通知出口后，若 bearer 文件缺失或 cindy-relay 用户无法读取，cindy-agent-net 会启动失败，整个中转都不可用。先用 root 执行以下命令，移除推送配置并恢复中转。

```sh
set -eu
rm /etc/systemd/system/cindy-agent-net.service.d/push.conf
systemctl daemon-reload
systemctl restart cindy-agent-net
systemctl is-active cindy-agent-net
```

重装中转后，cindy-relay 组的数字 ID 可能变化。重新启用出口前，先确认 bearer 文件存在，重新设置属组并检查权限。

```sh
set -eu
chgrp cindy-relay /etc/cindy-harmony-push/bearer
chmod 640 /etc/cindy-harmony-push/bearer
runuser -u cindy-relay -- test -r /etc/cindy-harmony-push/bearer
```

确认可读后再按「验证并启用」恢复 drop-in。

## 升级

在新版 push-bridge 目录执行，保留配置和密钥。

```sh
set -eu
app=/opt/cindy-harmony-push
cp "$app/bridge.mjs" "$app/bridge.previous"
install -m 644 bridge.mjs "$app/"
systemctl restart cindy-harmony-push
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18462/health
```

## 回退

只回退上一次程序升级可执行以下命令。

```sh
cp /opt/cindy-harmony-push/bridge.previous /opt/cindy-harmony-push/bridge.mjs
systemctl restart cindy-harmony-push
```

完全停用时先在手机连着中转时清空公钥并保存。卸载中转前，依次删除推送 drop-in、重新加载 systemd 配置、重启并确认 cindy-agent-net 正常运行，随后停止小服务。以下命令保留配置和密钥。

```sh
set -eu
rm /etc/systemd/system/cindy-agent-net.service.d/push.conf
systemctl daemon-reload
systemctl restart cindy-agent-net
systemctl is-active cindy-agent-net
systemctl disable --now cindy-harmony-push
```

以上命令成功执行完毕后，最后再从桌面端卸载中转。
