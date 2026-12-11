# 回环助手

手机连接主 LAN 的 Wi-Fi 后，通过路由器上的独立服务访问 `10.7.0.1`，手机无需开启 VPN

本插件只为回环建立 `ssloop0` TUN 接口，普通上网继续使用现有 Magic Catling 2，首次安装默认停用

软件中心简介为「为 SideStore、LiveContainer 提供局域网回环，手机无需另开回环 VPN」

当前版本为 `0.1.6`，目标环境是 RT-AX86U、Merlin 388.11、Linux 4.1.52、带 Koolshare 软件中心，`0.1.3` 已确认进程运行、接口启动和多行日志显示，手机刷新结果尚未确认

操作成功信息写入带时间的日志，操作期间按钮显示进度，失败时仍在页面提示，日志已展开时会在操作后更新，收起时不会自动展开

## 安装和使用

1. 下载 [最新离线安装包](release/loopback-0.1.6-ax86u.tar.gz)，在软件中心的「离线安装」上传
2. 从软件中心打开「回环助手」，勾选「启用回环」，点击「应用设置」
3. 手机连接主 LAN Wi-Fi，在 SideStore 的连接设置中使用设备地址 `10.7.0.1`，若版本提供「Use Local VPN」，关闭该选项
4. 手动刷新一个应用，确认成功且有效期延长

从旧版本升级时直接覆盖安装 `0.1.6`，安装器会将旧版 `sidestore` 登记迁移为 `loopback` 并清理旧入口，保留运行设置，无需先卸载

当前 ASUSGO 软件中心的详情抽屉只接收论坛详情，本插件元数据尚不能填充抽屉下方的介绍区域，需软件中心增加本地详情支持，插件管理页已包含作者、功能介绍及使用方法

管理页地址是 `http://路由器地址/Module_loopback.asp`，正常情况下软件中心的「已安装」列表会显示「回环助手」

插件状态会显示进程、接口和收发包计数，计数增加只证明有数据包经过，不能代替实际刷新验证

日志中的 `TUN device "ssloop0" is up` 表示专用接口已启动，上游程序不会逐包输出日志，正常运行且没有页面操作时可能一直只有这一行，页面启用、停用、重启的结果会另带时间写入同一日志

SideStore 的 VPN 自动发现和手动地址设置随版本变化，如果当前版本强制要求手机上存在 VPN，路由器上的服务无法让系统出现手机 VPN 接口，需要先解决该版本的地址选择问题，[相关上游讨论](https://github.com/SideStore/SideStore/issues/1378)

只处理主 LAN 的 IPv4 网络，不接入访客网络、其他 VLAN 或远程网络

## 停用和恢复

页面取消勾选「启用回环」并点击「应用设置」，会停止进程、取消开机启动和定时恢复，并删除插件自己的策略路由和防火墙链

页面不可用时，SSH 执行：

```sh
/koolshare/scripts/sidestore_loopback_service.sh stop
```

卸载可使用软件中心，也可以执行：

```sh
/koolshare/scripts/uninstall_loopback.sh
```

驱动加载使用固件自带的 `tun.ko`，停用时保留共享驱动和 `/dev/net/tun`，避免影响其他 VPN 服务

## 流量怎样回到手机

```text
手机 → AX86U 主 LAN → 10.7.0.1/32 → ssloop0
                                      ↓
                            sidestore-vpn 交换源、目标 IP
                                      ↓
手机 ← AX86U 主 LAN ← ssloop0 ← 10.7.0.1 发来的数据包
```

服务采用未修改的 [xddxdd/sidestore-vpn](https://github.com/xddxdd/sidestore-vpn)，固定提交 `1cb5f5d94e6f0baf4ed432d30b926bb0c39a9904`，源码和锁文件放在 `upstream/`，许可证为 Unlicense

启动时会添加以下资源：

| 资源 | 用途 |
| --- | --- |
| `ssloop0` | 专用的非持久 TUN 接口，进程退出时由内核移除 |
| 路由表 `10701` | 仅包含 `10.7.0.1/32 dev ssloop0` |
| 自动分配的入站优先级 | 主 LAN 发往 `10.7.0.1` 的流量进入专用表 |
| 自动分配的回送优先级 | 专用 TUN 发往主 LAN 的流量查询主路由表 |
| `raw/SSLOOP_RAW` | 原始包和反射包禁用连接跟踪 |
| `mangle/SSLOOP_MANGLE` | 对回环路径提前结束 mangle 表处理，绕过后续代理标记 |
| `filter/SSLOOP_FORWARD` | 只放行主 LAN 与专用 TUN 之间的回环流量，拒绝其他来源使用该接口 |

上游程序给点对点接口设置 `10.7.0.0` 和对端 `10.7.0.1`，Linux 会相应产生接口地址及关联路由，这些随专用接口一起移除

策略优先级从现有规则中选择两个空闲值，记录在运行目录中，恢复时复用，停止时按完整条件删除自己的规则

接口或路由表被其他服务占用时会报告冲突，不接管已有资源

插件会在共享防火墙链首增加跳转，未匹配的普通流量返回原链继续处理，匹配的回环流量会绕过后续代理标记和转发过滤，包括针对这段流量的家长控制等规则，其他服务若也使用 `10.7.0.1`，需要先处理地址冲突

插件通过软件中心自己的 `S/V/N/T` 钩子接入启动、WAN、防火墙和关闭事件，不改写用户的 `/jffs/scripts`，不重启 Magic Catling 2，不修改其配置或 DNS

启用后每分钟检查一次，恢复被防火墙重载清除的自有规则，并把自有跳转移回链首；代理插件单独重启后可能有最长约一分钟的恢复窗口，期间需要回环时可在页面点击重启服务，持续改写规则的插件仍需实机检查兼容性

## 从源码构建

需要 Python 3、Rustup 和可下载依赖的网络，项目固定 Rust `1.85.1` 和 `aarch64-unknown-linux-musl` 目标，使用随 Rust 提供的 `rust-lld` 链接

```sh
cd Merlin/Loopback
python3 build.py
```

产物为静态 AArch64 ELF，构建脚本会拒绝包含动态加载器或动态段的程序，安装包包含上游和依赖许可文件

压缩包根目录与软件中心模块名均为 `loopback`

`release/` 只保留最新安装包，成功构建后会删除本插件的旧版本安装包，Git 只收录源码和发布安装包，`build/`、Python 缓存、日志和临时文件不上传

本地检查：

```sh
python3 -m unittest discover -s tests -p 'test_*.py'
shellcheck -s sh loopback/install.sh loopback/uninstall.sh loopback/scripts/*.sh
```

自动测试使用命令替身检查规则的范围、恢复和清理，并检查实际归档中的静态程序；本地浏览器预览可检查页面和 API 交互，但这些均不执行路由器的真实内核网络路径

实机验收还需覆盖首次启用、手机刷新、Magic Catling 2 重启后的回环恢复、路由器重启、停用和卸载，并同时确认普通上网与 DNS 正常

打包结构参考 [Koolshare 软件中心开发指南](https://github.com/koolshare/rogsoft/blob/master/华硕路由器软件中心开发指南.md)
