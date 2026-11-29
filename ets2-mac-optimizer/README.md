# ETS2 本体优化器（macOS）

为原生 Mac 版《欧洲卡车模拟2》（Euro Truck Simulator 2，Steam AppID 227300）做一键底层优化的 Swift/SwiftUI 应用，重点针对 Apple Silicon MacBook Air。

> 非官方工具，与 SCS Software 无关。

## 功能

| 功能 | 实现方式 |
|---|---|
| 强制 Vulkan（MoltenVK） | 往 Steam 的 `localconfig.vdf` 写入启动参数 `-rdevice vk`，同时在 `config.cfg` 写入 `r_device "vk"`；另提供 `steam://run/227300//-rdevice vk/` 一键启动 |
| MoltenVK 驱动调优 | 通过 `launchctl setenv` 和登录项注入 MoltenVK 参数：`MVK_CONFIG_SHOULD_MAXIMIZE_CONCURRENT_COMPILATION=1`（并行编译着色器）、`MVK_CONFIG_LOG_LEVEL=1`、`MVK_CONFIG_RESUME_LOST_DEVICE=1`。可选的实验性参数（默认关闭）：异步队列提交、参数缓冲区、MTLHeap。**异步队列提交已确认会导致 ETS2 1.60 崩溃**，故从默认项中移除；旧版本注入的该参数会在新版本启动时自动清除 |
| 解除 30 帧锁 | 默认不限帧：60Hz 屏幕上，开着垂直同步而跑不满 60 帧时会被锁在 30 帧 |
| Steam 开销 | 关闭 ETS2 的 Steam 游戏内界面（`OverlayAppEnable 0`），加入 `-nointro` |
| 运行中验证 | 用 `sysctl(KERN_PROCARGS2)` 读取游戏进程实际收到的启动参数和环境变量，确认 Vulkan 和 MoltenVK 参数真的生效 |
| 性能测试 | 一键打开 Metal 性能 HUD（`MTL_HUD_ENABLED=1`），对比优化前后的帧数；游戏退出后自动关闭 |
| 系统检查 | 检查低电量模式、电池供电，以及游戏能否触发 macOS 游戏模式 |
| 低成本画质增强 | 各向异性过滤拉满（`r_anisotropy_factor`）、法线贴图、MLAA。Apple GPU 的纹理采样开销很低，几乎不耗帧（散热方案除外） |
| Photo Mode 黑图修复 | 自动检测新照片：Alpha 为 0 的**无损修复**（原图备份）；颜色数据全黑的提示用 **Vulkan 抓拍**（⌃⌥P，用系统截图按窗口原生分辨率保存） |
| 一键到底 | 默认优化后自动重启 Steam 并以 Vulkan 启动游戏 |
| Rosetta 检测 / 原生直启 | 读取游戏进程的实际运行架构。如果游戏含原生 arm64 代码却以 x86_64 转译运行（勾选了“使用 Rosetta 打开”，或被 Intel 版 Steam 拉起），会指出原因，并提供 **原生直启**：以 arm64 架构直接启动游戏，同时带上 Vulkan 参数和 MoltenVK 环境变量 |
| 能耗模式 | 读取 `pmset -g`；一键关闭低电量模式，支持的机型可一键切到高性能模式（需要管理员密码） |
| 游戏模式 | 默认全屏（`r_fullscreen 1`），macOS 只在全屏时开启游戏模式；如果装了 Xcode，游戏期间用 `gamepolicyctl game-mode set on` 强制开启，游戏退出后恢复为 auto |
| 调试残留清理 | 清除 launchd 会话中的 `MTL_DEBUG_LAYER`、`MTL_SHADER_VALIDATION`、`MVK_CONFIG_DEBUG`、`MVK_CONFIG_TRACE_VULKAN_CALLS`、`MVK_CONFIG_FORCE_LOW_POWER_GPU`、`VK_INSTANCE_LAYERS` 等变量，关闭 `g_texture_usage_stats` / `r_wireframe`；还原时全部恢复 |
| 分辨率不超过屏幕物理像素 | 从显示模式的原生标记读取面板真实分辨率。`r_mode` 超过面板像素时（例如 MacBook Air 默认缩放模式的后备缓冲 2940×1912 > 面板 2560×1664，或拔掉外接 4K 显示器后遗留的 3840×2160），降到面板原生分辨率。屏幕显示不出多余像素，画面完全一样，GPU 少渲染约 24%～50% 的像素 |
| 刷新率解锁 | ProMotion（120Hz）或外接高刷显示器上，`r_mode` 若仍记录 60Hz，全屏时屏幕会被锁在 60Hz。工具会把它改为屏幕最高刷新率（`NSScreen.maximumFramesPerSecond`） |
| 释放资源 | 统计每个前台应用（含其包内的辅助进程，例如浏览器渲染进程）的内存和 CPU 占用，以及内存压力和交换区用量；勾选后一键正常退出 |
| 双显卡 Intel Mac | 通过 `pmset gpuswitch 1` 固定使用独立显卡 |
| MoltenVK 升级（修改游戏本体） | 读取游戏包内 `libMoltenVK.dylib` 的版本（Mach-O `LC_ID_DYLIB`）和游戏的代码签名，即强化运行时和库验证授权。可以换成 Khronos 官方发布的新版：会检查架构、版本和签名限制，库验证开启时拒绝替换，避免游戏无法启动；原版先备份，替换后做 ad-hoc 签名；游戏更新后自动识别；可一键换回 |
| MoltenVK 一键自动升级 | 通过 GitHub API 获取 KhronosGroup/MoltenVK 最新正式版，下载 macOS 资源包，解压后定位 `dynamic/dylib/macOS/libMoltenVK.dylib`，再走与手动替换相同的校验和备份流程 |
| 停用刷屏模组 | 日志里报错最多的本地模组可一键移出 `mod/`（移到 `mod_disabled_by_optimizer/`），随时恢复 |
| 启动前清理后台（可选） | 启动游戏前自动退出建议退出的应用（默认关闭；应用会照常询问是否保存） |
| 崩溃分析与自愈 | 读取 `~/Library/Logs/DiagnosticReports/eurotrucks2-*.ips`，定位崩溃线程和模块：MoltenVK 异步提交队列、Metal HUD 注入、替换过的 MoltenVK、Rosetta 转译。提供一键修复（关闭相关参数、换回原版 MoltenVK、重启 Steam），游戏崩溃退出后会自动提示 |
| 日志诊断 | 分析 `game.log.txt` 的错误和警告，合并同类消息，找出报错最多的模组。不断报错的模组会造成持续卡顿 |
| 安装位置与磁盘 | 检查游戏是否装在外置或网络磁盘上，以及系统盘剩余空间（交换区和着色器缓存都在系统盘上） |
| 渲染参数优化 | 直接修改 `config.cfg`：阴影贴图/质量、草地与植被密度上限、交通密度上限、LOD 距离、后视镜距离/分辨率、反射、渲染缩放 |
| 帧率策略 | 垂直同步（省电、降温）或解除帧率限制 |
| 内存与加载 | 关闭在线加载画面；增大道路分段缓冲区（实验性） |
| 无风扇降频保护 | 监控系统热压力（`ProcessInfo.thermalState`），游戏中出现降频后，在游戏退出时自动切换到散热方案 |
| 一键应用 / 还原 | 修改前自动完整备份；“还原”只把本工具改过的变量改回原值，不影响你在游戏里改的其他设置 |
| 状态显示 | 当前方案、生效项数、被游戏改回的项、上次实际使用的渲染器 |
| 兼容性检测 | 游戏版本（日志 + Info.plist）、可执行文件架构（原生/Rosetta）、Vulkan 状态、存档与 Steam 账号 |
| 模组冲突检测 | 版本不兼容（`manifest.sii`）、多个模组覆盖同一文件（ZIP/文件夹格式）、画质/天气类模组提示 |

### 关于“同等画质帧数翻倍”

同等画质下，帧数的提升来自这几处：

1. **OpenGL → Vulkan（MoltenVK → Metal）**：这是最大的一块。macOS 的 OpenGL 停在 4.1，在 Apple Silicon 上还要经过一层转换，CPU 开销很大。城市、路口、车流密集这类 CPU 瓶颈场景收益最明显。
2. **解除垂直同步的 30 帧锁**：60Hz 屏幕上，显卡只能跑 45 帧时，开着垂直同步只显示 30 帧；关掉后同样的画面就能显示 45 帧。
3. **MoltenVK 参数**：异步提交，让渲染线程不用等 Metal；并行编译着色器，减少进入新区域时的卡顿。
4. **系统层面**：关闭 Steam Overlay，不开低电量模式，插电游戏，全屏运行以触发游戏模式。

如果你目前是 OpenGL + 垂直同步、并且卡在 30 帧左右，前两项叠加后**有机会接近翻倍**。如果已经在用 Vulkan 且不限帧，剩下的空间主要来自第 3、4 项，翻倍通常达不到。GPU 已经满载时（高渲染缩放、外接高分辨率显示器），只有降低分辨率或效果才能继续提帧，这就不是同等画质了。请用“性能测试”在同一地点、同一天气下实测，**不要只看本说明的估计**。

> MoltenVK 参数通过 launchd 会话环境传给 Steam，再由 Steam 传给游戏，所以修改后必须**重启 Steam**。工具里的“重启 Steam 并以 Vulkan 启动”会自动完成这一步。这些变量也会作用于之后启动的其他 MoltenVK 程序，但它们都不改变画面，还原时会全部移除。如果游戏通过 `VK_EXT_layer_settings` 自己设置了同名参数，以游戏的设置为准。

### Photo Mode 黑图（Vulkan）

Vulkan 渲染器下，游戏内拍照偶尔得到黑色图片，但系统截图拍到的画面是正常的。这说明画面本身渲染正确，问题出在游戏自己回读、保存照片的环节。这部分是游戏内部代码，外部工具改不了。本工具按两种情况处理：

1. **Alpha 通道为 0**：颜色数据完整，只是被标成全透明，所以看起来是黑的。本工具在游戏运行时每 10 秒检查一次新照片，发现后自动无损修复（只把 Alpha 标为“忽略”，不改任何颜色）。原图备份在 `~/Library/Application Support/ETS2MacOptimizer/photo_backups/`。
2. **颜色数据本身全黑**：文件里没有画面，无法恢复。本工具会播放提示音，并在游戏退出后提醒你。之后请在 Photo Mode 里构好图、隐藏界面，按 **⌃⌥P（Control + Option + P）**，本工具会用系统截图按窗口的原生像素分辨率保存为 `screenshot/ets2_vk_时间.png`。这一步需要授予“屏幕录制”权限，只需一次。

照片的保存位置随游戏版本变化，所以本工具在游戏用户目录下按图片扩展名递归查找（跳过 `mod` 等目录），不依赖某个固定路径。
关闭 Steam Overlay 后，Steam 自带的 F12 截图也会失效，这时可以改用 ⌃⌥P。

### 三种方案

* **画质等效（推荐）**：画面与原版**完全一致**，只做 Vulkan、帧率策略和加载优化。
* **均衡性能**：在此基础上给高负载参数加“上限”，**只有高于上限的值才会被降低**（例如 200% 渲染缩放降为 100%，默认值不动）。
* **无风扇散热保护**：为 MacBook Air 长时间游戏设计，画面会有可见变化。

对比表里每一项都标明了“画质影响：无影响 / 轻微 / 明显”。如果选的方案会改变画面，点优化前会再确认一次。

## 1. ETS2 文件的路径与修改方法

| 内容 | 路径 | 本工具是否修改 |
|---|---|---|
| 游戏程序 | `~/Library/Application Support/Steam/steamapps/common/Euro Truck Simulator 2/Euro Truck Simulator 2.app`（其他 Steam 库见 `steamapps/libraryfolders.vdf`） | ❌ 只读取版本与架构 |
| 全局配置 | `~/Library/Application Support/Euro Truck Simulator 2/config.cfg` | ✅ |
| 运行日志 | `~/Library/Application Support/Euro Truck Simulator 2/game.log.txt` | ❌ 只读取版本与渲染器 |
| 存档 | `…/Euro Truck Simulator 2/profiles/<十六进制名>/`、`steam_profiles/<…>/` | ❌ |
| 本地模组 | `…/Euro Truck Simulator 2/mod/` | ❌ 只扫描 |
| 创意工坊模组 | `~/Library/Application Support/Steam/steamapps/workshop/content/227300/` | ❌ 只扫描 |
| Steam 启动选项 / Overlay | `~/Library/Application Support/Steam/userdata/<账号ID>/config/localconfig.vdf` → `…/apps/227300/LaunchOptions`、`OverlayAppEnable` | ✅ |
| MoltenVK 环境变量 | launchd 用户会话（`launchctl setenv`）+ `~/Library/LaunchAgents/io.github.ets2macoptimizer.env.plist` | ✅ |
| 本工具备份与状态 | `~/Library/Application Support/ETS2MacOptimizer/` | ✅ |

`config.cfg` 每行格式为 `uset 变量名 "值"`。本工具逐行解析，只替换目标变量的值，保留原有的注释、顺序和换行风格。为避免写入无效项，**当前版本 `config.cfg` 里没有的变量不会被追加**（界面显示“此版本无该项”），只有 `r_device` 与 `r_vsync` 例外。

手动修改的方法相同：退出游戏，用文本编辑器打开 `config.cfg`，改值，保存。注意游戏**退出时会把内存中的设置写回 `config.cfg`**，Steam 退出时也会重写 `localconfig.vdf`，所以修改前必须先退出它们。本工具会自动检查这一点。

### 为什么没有二进制补丁

我评估过这条路，结论是不可行：

1. 游戏可执行文件带有开发商签名，改动任何字节都会让签名失效，Gatekeeper 会拒绝启动，只能重新自签名。
2. 游戏大约每月更新一次，每次都会替换可执行文件，补丁偏移随之变化，轻则失效，重则崩溃。
3. 影响性能的阴影、植被、交通、LOD 本来就由配置变量控制。在同等画质下，二进制补丁拿不到额外的帧率。
4. 修改 `base.scs` 等官方资源包会在更新或“验证文件完整性”时被还原，并且会破坏创意工坊兼容性。想替换资源，请用官方的 mod 机制。

Apple Silicon 上真正有效的“底层”优化，是让渲染从已停止更新的 OpenGL 4.1 换到 Vulkan → MoltenVK → Metal，这就是本工具的核心。

## 2. 编译成 .app

需要 macOS 13 或更高版本，以及 Xcode 15 或更高版本（或 Command Line Tools：`xcode-select --install`）。

```bash
cd ets2-mac-optimizer
swift test                          # 运行单元测试（可选）
./scripts/build_app.sh              # 编译当前架构
./scripts/build_app.sh universal    # 或者：Apple Silicon + Intel 通用版
open "build/ETS2 本体优化器.app"
```

产物在 `build/` 目录下：`ETS2 本体优化器.app` 和 `ETS2-Optimizer.zip`。脚本会做 ad-hoc 签名。因为没有公证，第一次打开时请**右键 → 打开**，或者运行：

```bash
xattr -dr com.apple.quarantine "build/ETS2 本体优化器.app"
```

如果想放一个图标，把 1024×1024 的 `icon.png` 放到 `Resources/` 目录，重新构建即可。

也可以用 Xcode 打开：`open Package.swift`，选 `ETS2Optimizer` scheme 运行。

仓库里还有一个 GitHub Actions 工作流（`.github/workflows/ets2-mac-optimizer.yml`），每次推送都会在 macOS 上测试并构建通用版 `.app`，构建好的 zip 可以在 Actions 页面下载。

## 3. 使用说明

1. 先运行一次游戏并正常退出，让游戏生成 `config.cfg` 和 `game.log.txt`。
2. 完全退出游戏和 Steam（菜单栏 Steam → 退出 Steam）。工具顶部会提示它们是否在运行，并提供“退出 Steam”按钮。
3. 在“一键优化”页选一个方案（要原版画质就选「画质等效」）和帧率策略，看一下对比表。
4. 点 **「一键优化游戏本体」**。
5. 默认会自动重启 Steam 并以 Vulkan 启动游戏（也可以手动点 **「重启 Steam 并以 Vulkan 启动」**）。游戏运行时，渲染器卡片会显示“运行中 · Vulkan ✓ / MoltenVK 参数已生效”；“兼容性检测”页会列出游戏实际收到的每一个参数。
6. 想看帧数，可以用菜单栏 **游戏 → 性能测试（Metal HUD）**：先在优化前测一次（或者先还原），再在优化后测一次，选同一地点对比 Metal HUD 上的帧数。
7. 不满意随时点 **「还原」**。“备份与还原”页还能把文件整体恢复到任意一次备份。
8. MacBook Air 用户可以在“散热保护”页开启自动降频保护。

## 4. 风险提示

* **Vulkan 参数没有官方文档**：`-rdevice vk` 是社区发现的参数，SCS 没有正式说明。少数版本或机型可能黑屏、闪退或画面异常。遇到时点“还原”即可回到 OpenGL。本工具会对比日志，提示“已设置但未生效”的情况。
* **联机**：游戏内的 Convoy 只要求所有人的游戏版本和模组一致。本工具只改本地画质与渲染设置，不碰存档，不影响联机资格。
* **游戏更新**：本工具不修改游戏 `.app` 里的任何文件，Steam 更新和文件校验都不受影响。不过更新偶尔会重置或改名配置变量，更新后重新检测并再优化一次即可。
* **游戏内设置**：在游戏“设置”里调整画质会覆盖本工具写入的值，状态卡片会显示“已被改回”。
* **散热保护**：macOS 不向普通应用开放温度和频率读数，本工具只能读取系统的热压力等级。ETS2 只在启动时读取配置，所以自动切换方案要到下次启动游戏才生效。
* **数据安全**：每次优化或还原前都会自动备份。最早的一份“原始”备份永远不会被自动清理。
* 修改游戏配置的风险由你自行承担。

## 项目结构

```
ets2-mac-optimizer/
├── Package.swift
├── Sources/
│   ├── ETS2Core/                 纯 Foundation 核心逻辑（可单元测试）
│   │   ├── ConfigFile.swift      config.cfg 解析与无损写回
│   │   ├── VDF.swift             Steam KeyValues 解析与序列化
│   │   ├── SteamLaunchOptions.swift  -rdevice vk 启动选项
│   │   ├── GamePaths.swift       路径探测（含多个 Steam 库）
│   │   ├── GameInspector.swift   版本、Mach-O 架构、渲染器检测
│   │   ├── OptimizationProfile.swift 三种方案与规则（上限、下限、设定值）
│   │   ├── Optimizer.swift       计划、应用、还原、状态
│   │   ├── BackupManager.swift   完整文件备份
│   │   ├── ModScanner.swift      模组扫描与冲突检测
│   │   └── Advisor.swift         优化建议
│   └── ETS2Optimizer/            SwiftUI 界面（仅 macOS）
├── Tests/ETS2CoreTests/          单元测试与端到端测试（模拟家目录）
└── scripts/build_app.sh          打包 .app
```
