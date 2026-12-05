# Evo Camera · iOS 原生版

用 SwiftUI 写的原生 iOS 相机，功能和界面跟网页版一致（暖白 + 陶土橙、浅色 / 深色、中英文、AI 构图、开场丝带动画）。
AI 构图改用苹果自带的 Vision 框架，在手机上本地识别，不联网。

不需要 Mac：代码推到 GitHub 后，GitHub 的云端苹果电脑会自动编译、签名、上传到 TestFlight。

## 代码结构（每块各管各的）

```
ios/
├── project.yml              工程设置（XcodeGen 按它生成 Xcode 工程）
├── ExportOptions.plist      上传 App Store 的设置
└── EvoCamera/
    ├── App/                 入口、把各模块串起来（CameraStore）、用户偏好
    ├── Camera/              相机硬件（镜头、变焦、对焦、闪光灯、拍照）+ 每帧画面流水线 + Metal 取景
    ├── Filters/             滤镜参数和 Core Image 调色（取景、拍照、录像、导入共用一套）
    ├── Composition/         AI 构图：识别（Vision）→ 场景 → 构图方案 + 评分 → 引导 / 自动放大
    ├── Capture/             成片处理、带滤镜录像、存相册
    ├── Motion/              陀螺仪：水平仪、横拿时图标跟着转
    ├── Localization/        中英文文字
    ├── Theme/               配色
    ├── UI/                  界面：Camera（主界面各部分）、Settings、Review、Intro、Components
    └── Resources/           图标、丝带图、App 图标
```

- 加新滤镜：`Filters/FilterParams.swift` 里 `FilterPreset.all` 加一行，`Localization/L10n.swift` 里加 `p1` 的中英文名。
- 改构图规则：`Composition/CompositionPlanner.swift`（纯计算，跟网页版 app.js 的 autoVariants / scoreU 一一对应）。

## 自动流程（GitHub Actions）

| 名字 | 什么时候跑 | 做什么 |
|---|---|---|
| iOS build check | 每次改了 `ios/` 自动跑 | 在云端苹果电脑上编译一遍，检查代码有没有错（不需要任何密钥） |
| iOS TestFlight | 你手动点，或提交说明里带 `[testflight]` | 打包、签名、上传到 TestFlight，并让旧的测试版过期 |
| iOS crash logs | 你手动点，或提交说明里带 `[crashlog]` | 从 App Store Connect 拉测试员上报的崩溃日志 |

---

## 第一次上 TestFlight：一步一步来（全程用 Windows 浏览器就行）

一共 6 步，第一次大约 20 分钟。之后每次更新只要做第 6 步。

### 第 1 步：注册 App 的"身份证号"（Bundle ID）

1. 打开 https://developer.apple.com/account/resources/identifiers/list ，用你的苹果开发者账号登录。
2. 点 **Identifiers** 旁边的蓝色 **+** 号。
3. 选 **App IDs** → Continue → 选 **App** → Continue。
4. **Description** 填 `Evo Camera`；**Bundle ID** 选 **Explicit**，填：
   ```
   io.github.yanjunh211dev.evocamera
   ```
5. 下面的功能列表什么都不用勾，点 Continue → Register。

### 第 2 步：在 App Store Connect 里建 App

1. 打开 https://appstoreconnect.apple.com/apps ，点左上角 **+** → **New App（新建 App）**。
2. 填：
   - Platforms：勾 **iOS**
   - Name：`Evo Camera`（名字被别人占了就换一个，比如 `Evo Camera - AI Framing`，以后能改）
   - Primary Language：**English (U.S.)**
   - Bundle ID：下拉选刚才注册的 `io.github.yanjunh211dev.evocamera`
   - SKU：随便填一个，比如 `evocamera`
   - User Access：Full Access
3. 点 Create。

### 第 3 步：生成 App Store Connect API 密钥（让 GitHub 能替你上传）

1. 打开 https://appstoreconnect.apple.com/access/integrations/api
   （或者：App Store Connect → **Users and Access（用户和访问）** → 顶部 **Integrations（集成）** → **App Store Connect API**）。
2. 第一次用会让你点 **Request Access**，同意条款就行。
3. 在 **Team Keys** 下点 **+**（Generate API Key）：
   - Name：`GitHub`
   - Access：选 **Admin**（需要 Admin 才能自动创建签名证书）
4. 生成后，页面上记下两样东西：
   - **Issuer ID**（在表格上方，一串带横杠的字母数字）
   - **Key ID**（这把密钥那一行，10 位字母数字）
5. 点那一行的 **Download** 下载 `AuthKey_XXXXXXXXXX.p8` 文件。**只能下载一次**，下载后保存好。

### 第 4 步：查你的 Team ID

打开 https://developer.apple.com/account ，往下找 **Membership details（会员资格详细信息）**，里面的 **Team ID** 是 10 位字母数字，记下来。

### 第 5 步：把 4 个密钥放进 GitHub

1. 打开 https://github.com/yanjunh211-dev/evo-camera/settings/secrets/actions
   （或者：仓库页面 → **Settings** → 左边 **Secrets and variables** → **Actions**）。
2. 点绿色 **New repository secret**，一个一个加，一共 4 个（Name 要一模一样，全大写）：

| Name | Secret 里填什么 |
|---|---|
| `ASC_KEY_ID` | 第 3 步的 Key ID |
| `ASC_ISSUER_ID` | 第 3 步的 Issuer ID |
| `ASC_KEY_P8` | 用"记事本"打开 `.p8` 文件，**全选复制全部内容**（包括 `-----BEGIN PRIVATE KEY-----` 和 `-----END PRIVATE KEY-----` 两行）粘贴进来 |
| `APPLE_TEAM_ID` | 第 4 步的 Team ID |

> 这些密钥只有 GitHub 的自动流程能用，别人（包括看你公开仓库的人）看不到。

### 第 6 步：打包上传

1. 打开 https://github.com/yanjunh211-dev/evo-camera/actions/workflows/ios-testflight.yml
2. 右边点 **Run workflow** → 分支选 **main** → 绿色 **Run workflow**。
   （这个按钮要等 PR 合并进 main 之后才会出现；在那之前，Claude 推送时在提交说明里写 `[testflight]` 也会自动上传。）
   每次上传成功后，会自动把 TestFlight 里更旧的版本设为"过期"（苹果不允许删除 build，过期后测试员就看不到了），只留最新一版。
3. 等 10–20 分钟，出现绿色对勾 ✅ 就是上传成功。红色叉 ❌ 的话把页面截图发给 Claude。
4. 再等 10–30 分钟，苹果处理完后：
   - 打开 App Store Connect → 你的 App → **TestFlight** 标签，能看到新版本。
   - 左边 **Internal Testing** 旁边点 **+** 建一个组（比如叫 `Me`），把你自己的 Apple ID 加进去，再把这个版本加到组里。
5. iPhone 上从 App Store 装 **TestFlight**，用同一个 Apple ID 登录，就能安装 Evo Camera 了。

以后每次更新：代码合并后，再做一次第 6 步就行，版本号（build）会自动加 1。
