# IPA 插件注入壳 App 使用说明（完整版）

> 这套系统分三件，**缺一不可**：
> ① 网站后台（发激活码 + 验激活码）　② 插件注入壳 IPA（用户装上去加插件用）　③ 插件 dylib（注入进目标 IPA 的功能模块）
>
> **壳 App 内置 7 个插件**：应用密码锁 / 去广告大全 / 授权防封 / 品牌信息替换 / 防调试防护 / 超级防闪退 / 滑动返回手势。
> 选一个 IPA，勾选要哪几个，一键注入，导出成品。

---

## 一、这套系统到底怎么运转（先看懂再动手）

```
【你 / 作者】
   1. 网站后台建应用 → 得到 AppKey / AppSecret
   2. 后台生成激活码 → 发给用户
   3. 把「授权壳 IPA」发给用户（就是 GitHub 编译出来的那个）

【用户】
   4. 用全能签给「授权壳 IPA」签名 → 装到自己手机
   5. 打开壳 App → 填你的服务器地址 + 账号 → 连上后台 → 选中你的应用
   6. 点「选择 IPA」→ 选中自己想授权的那个 IPA
   7. 点「一键植入授权插件」→ 壳 App 在本地把验证 dylib 注进去 → 导出新的 IPA
   8. 点「自动签名并一键安装」→ App 静默完成重签 → 客户直接点安装（全程不碰证书）
   9. 打开新 IPA → 弹激活码输入框 → 输入第 2 步你给的激活码 → 激活成功，正常使用

> 客户拿到成品后**唯一的动作就是输激活码**，签名/安装全部由壳 App 自动完成、客户无感。
```

**最重要的一条认知**（很多人在这里绕晕）：

| 常见误解 | 实际情况 |
| :--- | :--- |
| 加壳要传到服务器加工 | 加壳全程在**用户手机本地**完成，服务器只发码、验码 |
| 客户要自己导证书签名 | 不用。壳 App 内置自动签名，客户加壳后点「一键安装」即可，全程不碰证书 |
| 激活码是输进壳 App 的 | 激活码是输进**加壳后生成的新 IPA** 的 |
| 激活判断在服务器上弹窗 | 弹窗在目标 IPA 里（验证 dylib 干的），服务器只返回"通过/拒绝" |

**"直接安装"的技术本质**：iOS 装任何 App 都要有效签名。所谓"客户直接装"，是因为新 IPA 用**你的分发证书**（企业签/超级签）静默重签了——客户设备上早已信任这套证书，所以无感。签名这件事被壳 App 自动化了，不是消失了。

---

## 二、你（作者）要先做的三件事

### 1. 把网站后台部署到公网

壳 App 和新 IPA 都要连你的服务器，所以后台必须是**公网可访问**的地址（`http://` 或 `https://` 都可以，壳 App 内部已放行 HTTP）。
现成线上示例：`https://ipa.shengka.net/`（PHP 版）。自建时按 `docs/DEPLOY.md` 或 `php-app/docs/部署说明.md` 部署。

```bash
cd server
npm install
PORT=8080 node app.js
```

- 后台管理地址：`http://你的服务器IP:8080/`
- 默认管理员：`admin` / `admin123`（登录后立刻改密码）
- 用 Nginx 反 + 域名 + HTTPS 更稳，见 `docs/DEPLOY.md`

### 2. 建一个应用，拿到密钥

后台 → **应用管理** → 新建应用 → 记下生成的：

- `AppKey`：形如 `AK_XXXX`
- `AppSecret`：一长串密钥

这两个值会由壳 App 自动写进新 IPA，用户看不到、改不了。

### 3. 生成激活码发给用户

后台 → **卡密管理** → 选应用 → 选类型 / 有效期 / 设备上限 → 生成 → 把激活码发给你要授权的用户。

---

## 三、编译出「授权壳 IPA」（GitHub 自动编译）

你不用买 Mac、不用装 Xcode。把项目传到 GitHub，云端 macOS 机器会自动编译好 IPA 给你下载。

### 步骤

1. 在 GitHub 新建一个仓库（比如 `ipa-shell`）
2. 把整个 `ipachajian` 目录传上去（一键脚本见下）
3. 进入仓库 → **Actions** 标签 → 左边点 **编译授权壳 IPA** → 右边 **Run workflow** → 绿色按钮
4. 等 3～8 分钟，跑完后在本次运行的页面底部 **Artifacts** 里下载 `IPAShell.zip`
5. 解压得到 `IPAShell.ipa` —— 这就是发给用户的「授权壳 IPA」

### 上传到 GitHub（Windows）

先双击运行项目根目录的 **`登录授权.bat`**（首次登录；需要更换账号时用 **`重新登录GitHub.bat`**），
在弹出的浏览器窗口里登录 GitHub。登录完成后，在项目根目录打开 Git Bash 或 CMD，执行下面的命令上传：

```bat
@echo off
set REPO=https://github.com/你的名/ipa-shell.git
git init
git add .
git commit -m "IPA授权系统"
git branch -M main
git remote add origin %REPO%
git push -u origin main
```

推送成功后去 GitHub 仓库的 **Actions** 页面手动触发编译。
> 说明：仓库如果已经推送过，`git remote add origin` 会因已存在而报错，改用 `git remote set-url origin %REPO%` 即可。首次推送不需要 `-f` 强推。

> 首次推送会弹 GitHub 登录框（或需要 Personal Access Token），按提示登录一次即可。

---

## 四、用户侧完整操作流程（照着做就行）

| 步骤 | 用户操作 | 说明 |
| :--- | :--- | :--- |
| ① | 填服务器地址、后台账号密码 → 点「连接后台」 | 地址填你公网后台，如 `https://verify.xxx.com` |
| ② | 在应用选择器里选中你的应用 | AppKey / AppSecret 自动带入，用户不用手填 |
| ③ | 点「选择要加插件的 IPA 文件」 | 就是用户自己想改造的那个 App |
| ④ | 在插件区勾选要植入的插件（可全选） | 7 个插件任意组合，长按一行可改该插件的 JSON 配置 |
| ⑤ | 点「一键注入所选插件」 | 本地完成：解压 → 逐个拷 dylib → 逐个改 Mach-O → 写配置 → 打包 |
| ⑥ | 点「自动签名并一键安装」⭐ | App 静默重签 + 拉起安装，客户全程不碰证书 |
| ⑦ | 打开新 IPA → 输激活码（若勾了授权防封） | 输的是你后台发的码，之后自动放行 + 收远程公告 |

**客户全程只做 7 步、只手输一次激活码。** 签名和安装由「分发签名服务」（作者在系统设置里填一次地址）自动完成。

---

## 四之二、内置 7 个插件（勾选即用）

| 插件 | 产物 | 配置文件 | 作用 |
| :--- | :--- | :--- | :--- |
| 应用密码锁 | `AppLock.dylib` | `AppLockConfig.json` | 启动弹密码框，输对才进；错 5 次锁 30 秒 |
| 去广告大全 | `AdBlock.dylib` | `AdBlockConfig.json` | 三层拦截（视图 / 请求 / WebView），覆盖 AdMob、穿山甲、优量汇、百度、快手、Mintegral、Inmobi、AppLovin 等 |
| 授权防封 | `AuthGuard.dylib` | `AuthGuardConfig.json` | 本地授权码校验 + 设备绑定 + 防代理 / 防越狱 |
| 品牌信息替换 | `BrandKit.dylib` | `BrandKitConfig.json` | 运行时替换域名、品牌名、App 显示名 |
| 防调试防护 | `AntiDebug.dylib` | `AntiDebugConfig.json` | 检测 ptrace / Frida / 代理 / 越狱，可配强制退出 |
| 超级防闪退 | `AntiCrash.dylib` | `AntiCrashConfig.json` | 八层兜底：拦 exit/abort、吞异常、集合与 KVC 保护、断言抑制 |
| 滑动返回手势 | `SwipeBack.dylib` | `SwipeBackConfig.json` | 全屏左滑 / 右滑返回，弹窗下滑关闭，网页手势前进后退 |

### 配置怎么改

**方式一（推荐）**：壳 App 里**长按**某个插件行 → 弹出 JSON 编辑器 → 改完点保存。
- 保存后该行会显示「· 已自定义」，下次注入自动带上。
- 字段删掉会回落到插件内置默认值。

**方式二**：注入前用「授权码 / 卡密」输入框填激活码，会自动写进 `AuthGuardConfig.json` 的 `license`。

常用字段速查：

```jsonc
// AppLockConfig.json —— 密码锁
{ "password": "1234", "prompt": "请输入访问密码", "max_fail": 5, "lock_seconds": 30, "remember": true }

// AdBlockConfig.json —— 去广告，可按需关某一层
{ "block_view": true, "block_request": true, "block_splash": true,
  "block_reward": true, "block_web": true,
  "class_keywords": ["你的私有广告类名"], "url_keywords": ["ads.xxx.com"] }

// AuthGuardConfig.json —— 授权防封
{ "license": "你的卡密", "bind_device": true, "block_proxy": true, "block_jailbreak": true }

// BrandKitConfig.json —— 品牌替换
{ "enable": true, "domain": "new.example.com", "brand_name": "新品牌", "display_name": "新App名" }

// AntiCrashConfig.json —— 防闪退（全开，日志关）
{ "swallow_ns_exception": true, "block_jailbreak": true, "block_debugger": true,
  "block_suicide": true, "safe_collections": true, "safe_kvc": true,
  "suppress_asserts": true, "log": false }

// SwipeBackConfig.json —— 滑动返回
{ "enable": true, "fullscreen": true, "swipe_left_back": true, "swipe_right_back": true,
  "webview_gesture": true, "dismiss_modal": true, "tab_swipe": true, "haptic": true,
  "edge_width": 0, "exclude_classes": [] }
```

### 注入后的 IPA 里有什么

```
Payload/目标App.app/
├── Frameworks/AppLock.dylib          ← dyld 从这里加载（7 个都在）
├── Plugins/AppLock.dat … SwipeBack.dat  ← 防重签剔除的备份副本
├── AppLockConfig.json … SwipeBackConfig.json
└── IPAVerifyConfig.plist              ← 授权密钥（加密存储）
```

主可执行文件的 `LC_LOAD_DYLIB` 会按勾选顺序逐个追加，形如
`@executable_path/Frameworks/AppLock.dylib`。

### 分发签名服务怎么接（作者配置一次）

壳 App 的「分发签名服务地址」填你签名接口的地址即可，接口约定：

```
POST  https://你的签名服务/api/sign
Body: multipart/form-data，字段 ipa = 加壳后的成品 IPA
返回: {"code":0,"data":{"install_url":"itms-services://..."}}
      或 {"code":0,"data":{"manifest_url":"https://.../manifest.plist"}}
```

签名服务用你的企业签/超级签证书重签后，返回一个 `itms-services` 安装链接（或 manifest 地址），壳 App 自动拉起安装。这一步在你自己的分发平台上完成，证书不出你的服务器。

---

## 五、常见问题

**Q：为什么连不上后台？**
A：服务器地址要写完整（`https://` 开头或 `http://` 都行），手机和你服务器网络要通。后台默认 8080 端口，云服务器安全组记得放行。

**Q：加壳后的 IPA 装不上 / 一打开就闪退？**
A：三个原因——① 签名服务地址没填或签名服务不可用：在壳 App 里填好「分发签名服务地址」；② 目标 IPA 架构不符：壳 App 是 arm64，目标 IPA 通常也是 arm64，正常没问题；③ 目标 IPA 本身加了壳/加密（如 App Store 加密），需先用砸壳版。

**Q：激活码输错了会怎样？**
A：验证 dylib 连续失败 3 次会自动退出 App，防止绕过。

**Q：能改有效期、冻结卡密、发公告吗？**
A：都能，在网站后台操作，详见 `docs/API.md` 和后台界面。

**Q：GitHub 编译要钱吗？**
A：公开仓库的 Actions 有免费额度，个人用量完全够。

---

## 六、文件对应关系速查

| 文件 | 作用 | 谁用 |
| :--- | :--- | :--- |
| `shell-app/` | 授权壳 App 源码 | GitHub 编译成壳 IPA |
| `tweak/VerifyPlugin.m` | 验证插件（弹激活码、连后台、公告） | 编译成 dylib 内置进壳 App |
| `server/` | 网站后台 Node 版（发码/验码/管理） | 你部署到公网（二选一） |
| `php-app/` | 网站后台 PHP+MySQL 版（线上 `ipa.shengka.net` 同款） | 你部署到公网（二选一） |
| `ipa-injector/inject.py` | 服务端注入引擎（另一条省事路径） | 可选，命令行批量处理 |
| `.github/workflows/build.yml` | 自动编译配置（任务名「编译授权壳 IPA」） | 上传 GitHub 后自动跑 |

---

## 七、授权验证流程（插件与后台之间发生了什么）

> 这段讲清"输激活码后到底怎么判定的"，排障时很有用。插件源码在 `tweak/VerifyPlugin.m`，服务端逻辑见 `routes/verify.js`（Node）或 `php-app/routes/verify.php`（PHP）。

1. **内置密钥**：`inject.py` 注入时把 `AppKey / AppSecret / ServerURL` 写进 App 内的 `IPAVerifyConfig.plist`（壳 App 里由用户填服务器与选应用后自动写入）。
2. **弹窗取码**：插件从 `NSUserDefaults` 读缓存激活码；没有就弹输入框让玩家输入并缓存。
3. **签名请求**：`POST /api/verify`，Header 带 `X-App-Key`、`X-Timestamp`（秒）、`X-Nonce`（UUID）、`X-Sign`；签名原文 `AppKey|激活码|UDID|Timestamp|Nonce`，用 AppSecret 做 HMAC-SHA256。
4. **服务端四步校验**：① 签名与时间窗（300 秒内、nonce 未用过）→ ② 应用启用状态 → ③ 卡密存在/未冻结/未过期/属于本应用 → ④ UDID 设备绑定数未超上限。
5. **放行与保活**：通过则返回 `valid:true` 与到期时间、公告；插件启动 60 秒心跳 `/api/heartbeat` 保活并收公告。
6. **失败处理**：任一环节失败返回对应错误码（`1001`~`1008`），插件弹提示并清空本地激活码，连续 3 次失败自动退出。

> 常见坑：换应用后 AppKey/AppSecret 变了、但 IPA 还是旧密钥 → 报 `1002 签名校验失败`，需重新注入。
> 后台重置应用密钥（`regenerate`）后，所有已发出的 IPA 都要重新加壳。对接细节见 `docs/API.md`。
