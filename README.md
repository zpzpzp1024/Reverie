# Reverie

让一台越狱 iPhone 能长期待在车里：**车通电就唤醒，车断电就休眠**，避免停车期间被后台任务和常亮屏幕把电耗光。

当前版本 `0.1.2`，界面全中文。

## 使用范围

适用于：

- 固定在车里（支架 + 车载 USB 供电）的越狱 iPhone
- 越狱环境：Dopamine、palera1n 等 **rootless** 越狱，iOS 13 及以上
- 有线、无线 CarPlay 都可以用，不需要为休眠牺牲 CarPlay

前提假设：**熄火后车的 USB 口会断电**。如果那口是常电（不少车会延时断电甚至一直供电），手机会一直处于"充电中"，永远不会休眠。

不太适合：

- 日常主力机。休眠会挂起整机，期间后台活动、远程指令、定位全部停止
- 需要随时用"查找"定位的设备。休眠期间设备不可达

## 工作原理

| 事件 | 动作 |
| --- | --- |
| 解锁 | 打开 Wi-Fi/蓝牙，尝试连接设置里填写的车机网络（留空则交给系统自动重连） |
| 插上电源 | 退出休眠，恢复休眠前关闭的 Wi-Fi/蓝牙，屏幕保持熄灭 |
| 拔电 + 锁屏 + 没有 CarPlay + 9 秒宽限 | 进入休眠，关闭 Wi-Fi/蓝牙 |
| 连按音量减 5 次、控制中心开关、设置页按钮 | 手动唤醒：亮屏、解锁，90 秒内不再自动休眠 |
| 自动唤醒（插电） | 20 秒内不再自动休眠，留出 CarPlay 重连时间 |

细节：

- **9 秒宽限** = 3 秒轮询 × 3 次，用来等车机走完关机流程；期间一旦插电或 CarPlay 还在，计数清零
- **休眠** 调用 `IOPMSleepSystem` 挂起应用处理器（AP），相当于 iOS 自己的锁屏待机状态，只是由我们主动发起，不必等系统空闲
- **休眠关射频**：进入休眠时关闭 Wi-Fi 和蓝牙，唤醒时恢复休眠前的状态（原本就关着的不会被动打开）。不切飞行模式，蜂窝保留。无线 CarPlay 会话因此会断开，唤醒后由车机重新连接，插电后的 20 秒保护期就是留给重连的
- **解锁恢复**：3 秒轮询检测锁屏→解锁的跳变，解锁后无条件打开 Wi-Fi/蓝牙，然后按设置里的 SSID/密码主动 join（5 秒内不重复触发）。SSID 留空则跳过 join，仅打开射频；CarPlay 已连接时也跳过，避免打断会话
- **CarPlay 检测** 通过 SpringBoard 多出来的外接 `UIScreen` 判断，带 2 秒缓存，连接/断开变化会记日志（休眠期间轮询停摆，断开事件在唤醒后补记）
- 休眠期间 `IOPMSleepSystem` 不可达（查找、SSH、远程推送全部停止），插电是唯一可靠的自动唤醒源

## 设置项

设置 → Reverie。

| 设置项 | 默认 | 说明 |
| --- | --- | --- |
| 启用 | 开 | 总开关，关闭后所有自动行为停止 |
| 接上电源时唤醒 | 开 | 检测到充电立即退出休眠。这是整套方案的核心，建议保持开启 |
| 拔掉电源时休眠 | 开 | 断电后按规则进入休眠 |
| 仅在锁屏时休眠 | 开 | 亮屏使用中不休眠，防止正在操作时被挂起 |
| 使用 CarPlay 时也休眠 | 关 | 开启后忽略 CarPlay 会话强制休眠，会同时关掉 Wi-Fi/蓝牙，**CarPlay 必然断开**。只在完全不用 CarPlay，或怀疑 CarPlay 检测误判导致永不休眠时才打开 |
| 网络名称 (SSID) | 空 | 车机热点的名称。解锁后主动连接，留空则交给系统自动重连 |
| 密码 | 空 | 上面网络的密码，输入框为密文 |
| 立即休眠 | 按钮 | 主动挂起，之后插电或连按音量减 5 次唤醒 |
| 应用（右上角） | — | 保存配置并 Respring |

判定顺序：总开关 → 是否充电 → 是否在保护期内 → 是否锁屏 → 是否有 CarPlay → 宽限计数。

## 安装

### 从 Sileo 源

添加源 <https://zpzpzp1024.github.io/Reverie/>，安装 Reverie。

### 手动安装 deb

用 Filza 打开 `.deb` 选安装，或 SSH：

```sh
scp packages/lilliana.reverie_*_iphoneos-arm64.deb root@<iphone-ip>:/var/mobile/
ssh root@<iphone-ip>   # 默认密码 alpine
/var/jb/usr/bin/dpkg -i /var/mobile/lilliana.reverie_*_iphoneos-arm64.deb
sbreload
```

安装完必须 Respring。控制中心模块需要在"设置 → 控制中心"里手动添加，名字显示为"休眠"。

依赖：`mobilesubstrate`（ElleKit 可提供）、`preferenceloader`、`ccsupport`，iOS 13+。

> 包名 `lilliana.reverie` 与上游 Paisseon 的包相同。同时添加两个源时会被识别为同一个包的版本更新。

## 验证

所有事件同时写入 `/var/mobile/Library/Logs/Reverie.log`，可直接在 Filza 里打开，超过 256 KB 自动清空重写。

实时查看（日志是 info 级别，**必须加 `--info`**）：

```sh
log stream --info --style compact --predicate 'subsystem == "lilliana.reverie"'
```

注意：**USB 线也算充电**，接着电脑永远不会休眠。要在电池状态下测，事后再读日志文件。

解锁后（3 秒内），预期序列：

```
unlock detected: ensuring radios on
radios ensured on: wifi = true, bluetooth = true
wifi join: join:password: SSID = <车机网络名>
wifi associated SSID = <车机网络名>, target = <车机网络名>
carplay connected
```

锁屏状态下拔电，预期序列：

```
charger state changed, charging = false
carplay disconnected
sleeping, reason = autoSlept
radios off: wifi = true, bluetooth = true
IOPMSleepSystem
```

插电后：

```
charger state changed, charging = true
waking, reason = autoWoken
radios restored: wifi = true, bluetooth = true
```

判读：

| 日志现象 | 含义 |
| --- | --- |
| 没有 `coordinator started` | tweak 没加载：检查包是否装上、ElleKit 是否正常 |
| 有启动日志但从不出现 `sleeping` | 没锁屏、一直在充电，或处于保护期内 |
| `sleeping` 后没有 `IOPMSleepSystem` | 被 CarPlay 拦截，或 IOPM 连接没建立（看上一条 `IORegisterForSystemPower connect = 0`） |
| 反复 `carplay is active, staying awake` 但并没在用车机 | CarPlay 误判，可临时打开"使用 CarPlay 时也休眠" |
| `IOPMSleepSystem` 后立刻 `waking` | 刚睡就被叫醒，多半是供电接触不良或车机反复试探 |
| `radios off` 里 wifi/bluetooth 都是 `false` | 休眠前射频本来就关着，或私有类没找到（对照 ` restored` 那行是否也是 false） |
| 有 `radios off: ... = true` 但没有对应的 `radios restored` | 唤醒链路没走 `wake()`，检查 `/var/mobile/Library/Logs/Reverie.radios` 是否存在；存在时下次启动会自动补恢复 |
| 解锁后没有 `unlock detected` | 轮询没捕捉到锁→解锁跳变（3 秒一次，短暂解锁可能漏掉），或 tweak 未启用 |
| 有 `radios ensured on` 但没有 `wifi join` | SSID 留空，或当时 CarPlay 已连接（这两种情况会跳过 join，属正常） |
| `wifi join: no supported selector` | 当前 iOS 版本的 `WiFiManager` 没有已知 join 方法，主动连接不可用；把 SSID 留空改用系统自动重连 |
| `wifi associated SSID` 与 `target` 不一致 | 主动 join 失败；查密码是否正确，或改留空让系统自动重连 |
| 只有 `carplay connected` 没有后续 `disconnected` | 会话仍在，或休眠期间轮询停摆——断开事件会在唤醒后补记 |

> `IOPMSleepSystem` 这行是调用前写入的，代表"请求已发出"，不构成内核确认。真要确认睡实了，看日志时间戳的空档、SSH 是否冻结、以及一夜掉电（正常 1–3%）。

## 常见问题

**睡死了叫不醒**

连按音量减 5 次（前几次会被唤醒过程吃掉，所以是 5 次）；或直接插充电线（会自动唤醒但屏幕不亮）；都不行就快按音量加、再快按音量减，然后长按电源键直到出现苹果标志，Dopamine 需要重新引导。

**一夜掉电超过 5%**

先查熄火后 USB 是否还供电（充电中就永不休眠）；再翻日志，看是没睡，还是睡了被反复叫醒。

**为什么休眠要关 Wi-Fi 和蓝牙**

休眠时关掉射频省电，唤醒时恢复休眠前的状态。无线 CarPlay 会话会因此断开，唤醒后由车机重新发起连接。状态会落盘到 `/var/mobile/Library/Logs/Reverie.radios`，即使 SpringBoard 在休眠期间重启，下次启动也会补恢复，不会让射频一直关着。

**和普通锁屏待机有什么区别**

睡眠档位相同（iOS 没有更深的挂起到磁盘），区别在于时机和确定性：拔电锁屏 9 秒就睡，不等系统空闲计时；有后台任务拖着也照睡；被误唤醒后还能重新睡回去。

## 从源码构建

macOS + Theos + `iPhoneOS16.5.sdk` + `ldid`：

```sh
make setup          # 拉取 Jinx 与 JinxPrefs
make package FINALPACKAGE=1
```

产物在 `packages/`。CI（`.github/workflows/build.yml`）在每次推送时构建并上传 artifact；推送 `v*` 标签还会创建 Release 并把 `.deb` 挂上去，同时更新 `gh-pages` 上的 Sileo 源。

## 致谢

基于 [Paisseon/Reverie](https://github.com/Paisseon/Reverie)，设置界面使用 [Jinx](https://github.com/Paisseon/Jinx) 与 [JinxPrefs](https://github.com/Paisseon/JinxPrefs)。
