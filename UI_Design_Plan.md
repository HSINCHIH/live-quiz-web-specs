# Live Quiz Web — UI 設計規劃

> 設計風格參考：Figma Marketing Design System（`awesome-design-md/design-md/figma/DESIGN.md`）
> 技術規格參考：`spec/Live_Quiz_Web.md`

---

## 設計系統概要

### 色彩語義對照

| 場景 | Color Block | 語義 |
|---|---|---|
| 登入表單 | `block-lilac` `#c5b0f4` | 專業感入口 |
| 建立帳號 / 題目編輯 | `block-lime` `#dceeb1` | 建立 / 操作行動 |
| 等待室（玩家） | `block-cream` `#f4ecd6` | 溫暖等待 |
| 答對 | `block-lime` `#dceeb1` | 正確 / 成功 |
| 答錯 | `block-pink` `#efd4d4` | 錯誤提示 |
| 進行中狀態 | `block-mint` `#c8e6cd` | 進行狀態 |
| 遊戲結束 | `block-navy` `#1f1d3d` | 儀式感收尾 |
| 帳號封鎖 / 停用 | `block-pink` `#efd4d4` | 警告狀態 |
| 帳號正常 | `block-mint` `#c8e6cd` | 正常狀態 |
| 房間等待中 | `block-cream` `#f4ecd6` | 等待狀態 |
| 房間進行中 | `block-lime` `#dceeb1` | 進行中 |

### 排版規則

- **字體**：`figmaSans`（替代：Inter Variable）用於所有正文與標題；`figmaMono`（替代：JetBrains Mono）僅用於 eyebrow 標籤與 caption
- **按鈕**：全部使用 pill 形狀（`rounded.pill` = 50px）
- **主要行動**：`button-primary`（黑底白字），每個 viewport 內不超過一個
- **次要行動**：`button-secondary`（白底黑字）
- **色塊間距**：每兩個 color-block 之間必須回到白色 canvas，間距 `spacing.section` = 96px

### 狀態 Chip 規格

```
狀態 Chip = rounded.pill + padding 4px 12px + typography.caption (figmaMono uppercase)
waiting  → background: block-cream,  ink text
playing  → background: block-lime,   ink text
ended    → background: surface-soft, ink text (opacity 70%)
active   → background: block-mint,   ink text
expired  → background: block-pink,   ink text
banned   → background: block-navy,   inverse-ink text
```

---

## 頁面列表

| 路徑 | 名稱 | 主要使用者 |
|---|---|---|
| `/host/login` | 共用登入頁 | Host + Super Admin |
| `/super-admin` | 系統管理後台 | Super Admin |
| `/host/dashboard` | 主持人控制台 | Host |
| `/host/questions?room={id}` | 題目編輯器 | Host |
| `/host/live?room={id}` | 現場控制 + 大螢幕 | Host |
| `/play?room={id}` | 玩家行動端 | Player |

---

## Page 間互動關係

```
/host/login
    │
    ├─ (role = super_admin) ─────→ /super-admin
    │                                   └─ 所有帳號操作在同一頁完成
    │
    └─ (role = host) ────────────→ /host/dashboard
                                        │
                                        ├─ 「管理題目」──→ /host/questions?room={id}
                                        │                        └─ 「← 返回」→ /host/dashboard
                                        │
                                        └─ 「啟動遊戲」─→ /host/live?room={id}
                                                              │
                                                              │  QR Code / 加入網址
                                                              ↓
                                                        /play?room={id}
                                                              │
                                            玩家與主持人畫面透過
                                            Supabase Realtime 雙向同步驅動
```

---

## Page 1 — `/host/login`（共用登入頁）

### 用途
Host 與 Super Admin 共用的登入入口。登入後依 `app_metadata.role` 自動導向對應頁面。

### 版面結構

```
┌─────────────────────────────────────┐
│  Logo          figmaMono: LIVE QUIZ │  ← Top Nav (height 56px, canvas bg)
├─────────────────────────────────────┤
│                                     │
│   ┌─────────────────────────────┐   │
│   │  [Lilac color-block]        │   │  ← rounded.lg, padding 48px
│   │                             │   │
│   │  display-lg: 歡迎回來       │   │
│   │                             │   │
│   │  [Email input]              │   │
│   │  [Password input]           │   │
│   │                             │   │
│   │  [button-primary: 登入]     │   │
│   │                             │   │
│   │  (錯誤訊息區域)              │   │
│   └─────────────────────────────┘   │
│                                     │
└─────────────────────────────────────┘
```

### 元件清單

| 元件 | 規格 |
|---|---|
| Top Nav | `components.top-nav`，左側 Logo + figmaMono eyebrow `LIVE QUIZ` |
| Lilac color-block | `components.color-block-section-lilac`，置中，最大寬度 480px |
| 標題 | `typography.display-lg`「歡迎回來」 |
| Email 輸入 | `components.text-input`，placeholder `you@example.com` |
| 密碼輸入 | `components.text-input`，type password |
| 登入按鈕 | `components.button-primary` pill，全寬 |
| 錯誤訊息 | `typography.body-sm`，ink 色，顯示帳號封鎖 / 密碼錯誤 / 帳號到期提示 |

### 互動規則
- 帳號到期：顯示「帳號已到期，請聯絡管理員續約」
- 帳號封鎖：顯示「帳號已停用」
- 密碼錯誤：顯示「Email 或密碼不正確」
- 登入成功 → `super_admin` 導向 `/super-admin`；其餘導向 `/host/dashboard`

---

## Page 2 — `/super-admin`（系統管理後台）

### 用途
建立主持人帳號、續約、封鎖、調整同時房間配額。

### 版面結構

```
┌─────────────────────────────────────────────────────┐
│  Logo   figmaMono: SUPER ADMIN          [登出]       │  ← Top Nav
├─────────────────────────────────────────────────────┤
│                                                     │
│  headline: 主持人帳號管理   [button-primary: 新增主持人] │
│                                                     │
│  ┌──────────────────────────────────────────────┐   │
│  │ 顯示名稱 │ Email │ 狀態    │       授權期間        │ 配額 │ 操作 │   │  ← hairline 分隔表格
│  ├──────────────────────────────────────────────┤   │
│  │ Mark    │ ...   │[Mint]   │ 2026-05-01~2027-01-31 │  1  │ ••• │   │
│  │ Alice   │ ...   │[Pink]   │ 2025-01-01~2026-03-31 │  2  │ ••• │   │
│  │ Bob     │ ...   │[Cream]  │ 2026-06-01~2026-12-31 │  1  │ ••• │   │  ← PENDING（未到開始日）
│  └──────────────────────────────────────────────┘   │
│                                                     │
│  ┌──────────────────────────────────────────────┐   │
│  │  [Lime color-block: 新增主持人表單]            │   │  ← 點擊「新增主持人」展開
│  │  Email / 密碼 / 授權起訖日（DatePicker×2）/ 同時房間數  │   │
│  │  [button-primary: 建立帳號]                   │   │
│  └──────────────────────────────────────────────┘   │
│                                                     │
└─────────────────────────────────────────────────────┘
```

### 元件清單

| 元件 | 規格 |
|---|---|
| Top Nav | Logo + figmaMono badge `SUPER ADMIN` + `button-tertiary-text` 登出 |
| 頁面標題 | `typography.headline`「主持人帳號管理」|
| 新增按鈕 | `components.button-primary` pill「新增主持人」（右對齊）|
| 帳號列表 | `pricing-card` 容器 + hairline 分隔，每列顯示主持人資訊 |
| 狀態 chip | pill chip：Mint=授權中（ACTIVE）、Cream=尚未開始（PENDING）、Pink=已到期（EXPIRED）、Navy=封鎖（BANNED）|
| 操作按鈕 | `button-secondary` pill：「續約」「停用/解封」「調整配額」|
| 建立帳號表單 | Lime color-block，包含 Email / 密碼 / DatePicker / 數字 input |
| 確認刪除 | overlay-scrim + 白色確認卡片（`rounded.lg`）|

### 互動規則
- 「新增主持人」→ 頁面底部展開 Lime color-block 表單（或 modal）
- 「停用」→ 確認對話框（二次確認），確認後執行 `ban_host`
- 「解封」→ 直接執行 `unban_host`，無需二次確認
- 「調整配額」→ inline 數字輸入欄位切換為可編輯狀態

---

## Page 3 — `/host/dashboard`（主持人控制台）

### 用途
管理所有房間，進入題目編輯或啟動遊戲。

### 版面結構

```
┌──────────────────────────────────────────────┐
│  Logo   figmaMono: DASHBOARD   {name}  [登出] │  ← Top Nav
├──────────────────────────────────────────────┤
│                                              │
│  headline: 我的房間    [button-primary: 建立房間] │
│                                              │
│  ┌────────────────┐  ┌────────────────┐      │
│  │ [pricing-card] │  │ [pricing-card] │      │  ← 房間卡片 grid
│  │                │  │                │      │
│  │ Room #A1B2     │  │ Room #C3D4     │      │
│  │ [Cream] 等待中 │  │ [Lime] 進行中  │      │
│  │ 共 10 題       │  │ 共 8 題        │      │
│  │                │  │                │      │
│  │ [管理題目]     │  │ [進入控制台]   │      │
│  │ [啟動遊戲]     │  │                │      │
│  └────────────────┘  └────────────────┘      │
│                                              │
└──────────────────────────────────────────────┘
```

### 元件清單

| 元件 | 規格 |
|---|---|
| Top Nav | Logo + figmaMono `DASHBOARD` + 主持人名稱 + `button-tertiary-text` 登出 |
| 建立房間按鈕 | `components.button-primary` pill（右對齊）|
| 房間卡片 | `components.pricing-card`（`rounded.lg`，hairline border，padding 24px）|
| 房間狀態 chip | Cream=waiting、Lime=playing、surface-soft=ended |
| 題目數量 | figmaMono caption `{N} 題` |
| 「管理題目」| `button-secondary` pill（`waiting` 狀態顯示，`playing` 時 disabled）|
| 「啟動遊戲」| `button-primary` pill（僅 `waiting` 狀態顯示）|
| 「進入控制台」| `button-primary` pill（僅 `playing` 狀態顯示）|
| 「查看結果」| `button-secondary` pill（僅 `ended` 狀態顯示）|
| 「刪除」| `button-tertiary-text`（`waiting` / `ended` 狀態顯示，需二次確認）|

### 各狀態按鈕組合

| 狀態 | 按鈕列 |
|---|---|
| `waiting` | 「管理題目」(secondary) ＋ 「啟動遊戲」(primary) ＋ 「刪除」(tertiary) |
| `playing` | 「管理題目」(secondary, disabled) ＋ 「進入控制台」(primary) |
| `ended` | 「查看結果」(secondary) ＋ 「刪除」(tertiary) |

### 互動規則
- `playing` 狀態的房間：「管理題目」disabled，顯示 disabled 樣式（opacity 50%）
- 刪除房間：二次確認 modal，確認文字需手動輸入 Room ID 或點擊確認
- 「啟動遊戲」→ 導向 `/host/live?room={id}`
- 「查看結果」→ 導向 `/host/live?room={id}`（複用 State D 的 Navy 排行榜畫面，不需要額外頁面）

---

## Page 4 — `/host/questions?room={id}`（題目編輯器）

### 用途
新增、編輯、排序題目與選項，含圖片上傳。

### 版面結構（雙欄）

```
┌─────────────────────────────────────────────────────────┐
│  ← 返回 Dashboard   figmaMono: ROOM {id}   [題庫鎖定標語] │  ← Top bar
├──────────────────┬──────────────────────────────────────┤
│  題目列表         │  題目編輯區                           │
│  (左欄 240px)    │  (右欄，Lime color-block)             │
│                  │                                      │
│  [Q1] 第一題 ... │  figmaMono: Q{N}                     │
│  [Q2] 第二題 ... │                                      │
│  ▶ [Q3] 當前 ... │  [題目文字 textarea]                  │
│  [Q4] ...        │  [題目圖片上傳區]                     │
│                  │                                      │
│                  │  作答秒數：[input stepper]            │
│                  │                                      │
│  [+ 新增題目]    │  選項：                               │
│                  │  ┌──────────┐  ┌──────────┐         │
│                  │  │ A [text] │  │ B [text] │         │
│                  │  │ [圖片]   │  │ [圖片]   │         │
│                  │  └──────────┘  └──────────┘         │
│                  │  ┌──────────┐  ┌──────────┐         │
│                  │  │ C [text] │  │ D [text] │         │
│                  │  │ [圖片]   │  │ [圖片]   │         │
│                  │  └──────────┘  └──────────┘         │
│                  │                                      │
│                  │  正確答案：[A] [B] [C] [D] pill 選擇  │
│                  │                                      │
│                  │  [button-primary: 儲存題目]           │
│                  │  [button-tertiary: 刪除此題]          │
└──────────────────┴──────────────────────────────────────┘
```

### 元件清單

| 元件 | 規格 |
|---|---|
| 頂部 breadcrumb | `button-tertiary-text`「← 返回 Dashboard」+ figmaMono `ROOM {id}` |
| 鎖定提示 | figmaMono caption `LOCKED — 遊戲進行中，題庫已鎖定`（`playing` 時顯示）|
| 題目列表 | 左欄，每項為 `template-card` 風格，可點擊切換，選中加 black 左邊線 |
| 新增題目按鈕 | `button-secondary` pill，左欄底部 |
| 題目編輯 color-block | Lime color-block（`playing` 時全體 disabled + opacity 降低）|
| 題目文字 | `text-input` textarea |
| 圖片上傳 | 虛線框（`rounded.md`），支援拖拉與點擊，顯示上傳後預覽 |
| 選項卡片 | 4 個 `feature-illustration-tile`（2×2），各含文字輸入 + 圖片上傳 |
| 正確答案 | A / B / C / D pill toggle（`pricing-tab-default` / `pricing-tab-selected`）|
| 儲存按鈕 | `button-primary` pill |
| 刪除按鈕 | `button-tertiary-text`，點擊後需確認 |

### 互動規則
- `playing` 狀態：整個編輯區 disabled，所有 input readonly，按鈕 disabled
- 圖片上傳：前端先驗證 MIME type（jpg/png/webp）與大小（≤5MB）再上傳
- 題目至少需填寫「文字」或「圖片」其中之一（`content` / `image_url`）
- 每個選項同樣至少需有文字或圖片

### 題目排序規則

| 規則 | 行為 |
|---|---|
| 列表顯示順序 | 依 `order_num` **升冪**排列（第 1 題在最上面，代表遊戲中第一個出場）|
| 新增題目 | `order_num = 現有最大值 + 1`，新題目加在列表**最下方** |
| 拖拉排序 | 拖拉完成後，批次更新從移動位置起到受影響範圍內所有題目的 `order_num`（重新從 1 連續賦值）|
| 刪除題目 | 刪除後不自動重排 `order_num`（允許不連續），播放時仍依升冪順序正確執行 |

---

## Page 5 — `/host/live?room={id}`（現場控制 + 大螢幕）

此頁根據遊戲狀態機動態切換版面，兼顧大螢幕投影與主持人操作。

---

### State A — 等待中（`status = waiting`）

```
┌──────────────────────────────────────────────┐
│  figmaMono: LIVE  Room {id}      [結束房間]   │  ← Top bar
├──────────────────────────────────────────────┤
│                                              │
│         display-lg: 掃碼加入                  │
│                                              │
│         ┌────────────────────┐               │
│         │                    │               │
│         │     [QR Code]      │               │  ← 大尺寸，置中
│         │                    │               │
│         └────────────────────┘               │
│                                              │
│         figmaMono: {join_url}                │
│                                              │
│    [Mint chip] 共 {N} 題                     │
│    body: 已加入 {count} 人                    │
│                                              │
│    [玩家暱稱列表，inline chips]               │
│                                              │
│         [button-primary: 開始遊戲]            │
│                                              │
└──────────────────────────────────────────────┘
```

---

### State B — 題目進行中（`playing` + `show_answer = false`）

```
┌──────────────────────────────────────────────┐
│  figmaMono: Q{N} / {TOTAL}   已答 {x}/{n} 人  [QR]  │  ← Top bar，右側加 QR icon 按鈕
├──────────────────────────────────────────────┤
│  ████████████████░░░░░░░░░  {sec}s            │  ← Countdown progress bar
├──────────────────────────────────────────────┤
│                                              │
│  display-lg: {題目文字}                       │
│  [題目圖片（若有）]                            │
│                                              │
│  ┌───────────────┐  ┌───────────────┐        │
│  │  A  {選項文字} │  │  B  {選項文字} │        │  ← feature-illustration-tile 2×2
│  │  [圖片（若有）]│  │  [圖片（若有）]│        │
│  └───────────────┘  └───────────────┘        │
│  ┌───────────────┐  ┌───────────────┐        │
│  │  C  {選項文字} │  │  D  {選項文字} │        │
│  └───────────────┘  └───────────────┘        │
│                                              │
│         [button-primary/secondary: 公布答案]  │  ← 倒數未結束=secondary；結束=primary
│                                              │
└──────────────────────────────────────────────┘
```

---

### State C — 公布答案（`show_answer = true`）

```
┌──────────────────────────────────────────────┐
│  figmaMono: Q{N} / {TOTAL}   ANSWER REVEALED  [QR]  │  ← 右側保留 QR icon 按鈕
├──────────────────────────┬───────────────────┤
│  題目 + 選項區域           │  排行榜           │
│                          │                   │
│  display-lg: {題目文字}   │  headline: TOP 5  │
│                          │                   │
│  ┌──────┐  ┌──────┐      │  1. {name} {score}│
│  │A[Lime]│  │B[soft]│     │  2. {name} {score}│  ← 正確=Lime；錯誤=surface-soft
│  └──────┘  └──────┘      │  3. {name} {score}│
│  ┌──────┐  ┌──────┐      │  4. ...           │
│  │C[soft]│  │D[soft]│     │  5. ...           │
│  └──────┘  └──────┘      │                   │
│                          │                   │
├──────────────────────────┴───────────────────┤
│   [button-secondary: 結束遊戲]  [button-primary: 下一題]   │
│   （最後一題時「下一題」disabled）                          │
└──────────────────────────────────────────────┘
```

---

### State D — 遊戲結束（`status = ended`）

```
┌──────────────────────────────────────────────┐
│  [Navy color-block 全版，inverse-ink 文字]    │
│                                              │
│    display-xl: 遊戲結束                       │
│                                              │
│    ┌──────────────────────────────────┐      │
│    │  1. {name}  ········  {score}    │      │
│    │  2. {name}  ········  {score}    │      │  ← 最終排行榜 Top 10
│    │  ...                             │      │
│    └──────────────────────────────────┘      │
│                                              │
│    [button-secondary inverse: 返回控制台]     │
│                                              │
└──────────────────────────────────────────────┘
```

### 元件清單

| 元件 | 規格 |
|---|---|
| 頂部狀態 bar | figmaMono eyebrow（題號 / 狀態標示）+ 已作答人數 |
| Countdown bar | 線條式 progress bar，寬度即時縮減，歸零後變紅（`block-pink`）|
| 題目顯示 | `typography.display-lg`，超過 2 行自動縮小字級 |
| 選項 tile | `feature-illustration-tile`（`rounded.md`），公布答案後依正確性切換色塊 |
| QR Code | 標準 QR Code widget，大尺寸置中（State A）|
| QR icon 按鈕 | `button-icon-circular`（40px，`Icons.qr_code`），出現於 State B / C 的 AppTopNav trailing；點擊開啟 QR Dialog |
| QR Dialog | `showDialog` 彈出，內含 QR Code（size: 240）+ 加入網址 figmaMono caption + `button-secondary`「關閉」|
| 玩家列表 chips | figmaMono caption，`rounded.pill` chips |
| 排行榜 | `pricing-card` 容器，每項 `pricing-card-feature-row` 風格 |
| 控制按鈕 | 底部固定列，`button-primary` + `button-secondary` pill 組合 |

### QR Dialog 規格

遊戲進行中（State B / C）主持人可能需要讓遲到或斷線的賓客重新掃碼，故在 top bar 保留 QR 圖示按鈕。

**出現時機**：State B（題目進行中）和 State C（公布答案）的 `AppTopNav.trailing`。State A 已有全版 QR Code，不需要此按鈕。State D（遊戲結束）不需要（遊戲已結束，不接受新玩家加入）。

```dart
// host_live_screen.dart 內的 private widget
class _QrIconButton extends StatelessWidget {
  const _QrIconButton({required this.joinUrl});
  final String joinUrl;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.qr_code),
      color: AppColors.ink,
      tooltip: '顯示加入 QR Code',
      onPressed: () => showDialog(
        context: context,
        builder: (_) => Dialog(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(AppRadius.lg),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('掃碼加入', style: AppTextStyles.headline),
                const SizedBox(height: AppSpacing.lg),
                QrImageView(data: joinUrl, size: 240),
                const SizedBox(height: AppSpacing.md),
                Text(
                  joinUrl,
                  style: AppTextStyles.eyebrow,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('關閉'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
```

**使用方式**（State B / C 的 AppTopNav）：

```dart
AppTopNav(
  label: 'Q${n} / ${total}   已答 ${answered}/${total} 人',
  trailing: [_QrIconButton(joinUrl: joinUrl)],
)
```

---

## Page 6 — `/play?room={id}`（玩家行動端）

行動優先設計，每個狀態佔滿全螢幕。觸控目標最小 44px。

---

### State A — 暱稱輸入

```
┌─────────────────────────┐
│ [Cream color-block 全版] │
│                         │
│ figmaMono: ROOM {id}    │  ← eyebrow
│                         │
│ headline: 輸入你的暱稱   │
│                         │
│ [text-input 暱稱]        │
│                         │
│ [button-primary: 加入遊戲]│  ← 全寬 pill
│                         │
│ (錯誤：暱稱已被使用)      │
│                         │
└─────────────────────────┘
```

---

### State B — 等待室（`waiting`）

```
┌─────────────────────────┐
│ figmaMono: ROOM {id}    │
│ body: Hi, {nickname}!   │
│                         │
│ display-lg: 等待主持人   │
│             開始遊戲     │
│                         │
│ [Mint chip] 共 {N} 題   │
│ body-sm: {count} 人加入  │
│                         │
│ (loading indicator)     │
└─────────────────────────┘
```

---

### State C — 題目作答（`playing` + `show_answer = false`）

```
┌─────────────────────────┐
│ figmaMono: Q{N} / {TOT} │
│ ████████████░░░  {sec}s │  ← Countdown bar
├─────────────────────────┤
│                         │
│ headline: {題目文字}     │
│ [題目圖片（若有）]        │
│                         │
│ [button-secondary: A]   │  ← 全寬 pill
│ [button-secondary: B]   │
│ [button-secondary: C]   │
│ [button-secondary: D]   │
│                         │
└─────────────────────────┘
```

- 選擇後：被選中的按鈕切換為 **`blockLilac` 背景 + `primary`（黑）2px 邊框 + `ink` 文字**，其餘按鈕保持可點擊（允許換答案）
- **倒數結束前可換答案**：點擊其他選項即更新選擇，DB 以 UPSERT 寫入（見 `spec/Live_Quiz_Web.md` 第 2 條）
- **倒數歸零後鎖定**：所有按鈕 disabled，不可再選或換答案
- 鎖定後顯示「等待主持人公布答案...」

---

### State D — 等待公布（倒數歸零，`show_answer = false`）

```
┌─────────────────────────┐
│ figmaMono: Q{N} / {TOT} │
├─────────────────────────┤
│                         │
│ 選項保持鎖定狀態          │
│ (已選=Lilac底+黑框；未選=可點擊換答案)│  ← 倒數中；歸零後全部 disabled
│                         │
│ body: 等待主持人公布答案  │
│ (loading indicator)     │
│                         │
└─────────────────────────┘
```

---

### State E — 答案公布（`show_answer = true`）

```
┌─────────────────────────┐
│ figmaMono: Q{N} / {TOT} │
├─────────────────────────┤
│                         │
│ [Lime]  A  ✓ 正確答案   │  ← 正確選項：Lime color-block
│ [Pink]  B  ✗ (你的選擇) │  ← 答錯時玩家選的：Pink color-block
│ [soft]  C               │  ← 其餘：surface-soft
│ [soft]  D               │
│                         │
├─────────────────────────┤
│ display-lg: +{score}    │  ← 本題得分（答對顯示 +1000~+1500）
│ body: 累積 {total} 分   │
│ body-sm: 目前第 {rank} 名│
├─────────────────────────┤
└─────────────────────────┘
```

- 答對且選擇為正確答案：只顯示 Lime（答對 + 答案一致）
- 答對（答案是 A，玩家選 A）：Lime block，無 Pink block

---

### State F — 遊戲結束（`status = ended`）

```
┌─────────────────────────┐
│ [Navy color-block 全版]  │
│                         │
│ figmaMono: GAME OVER    │
│                         │
│ display-lg: 第 {rank} 名 │  ← 玩家最終名次（inverse-ink）
│ headline: {score} 分    │
│                         │
│ ─────────────────────── │
│                         │
│ body: 排行榜 Top 5       │
│ 1. {name}  {score}      │
│ 2. {name}  {score}      │
│ ...                     │
│                         │
└─────────────────────────┘
```

### 元件清單

| 元件 | 規格 |
|---|---|
| Countdown bar | 頂部線條式，即時縮減 |
| 答案按鈕 | 全寬 pill，最小高度 44px，`rounded.pill` |
| 選項狀態切換 | 未選=secondary（白底黑框，可點擊）；已選=blockLilac 底+黑 2px 框（倒數中可換答案）；倒數歸零後全部 disabled；答對=Lime block；答錯=Pink block |
| 得分顯示 | `typography.display-lg`，+{score} 動態浮現 |
| 最終排行榜 | Navy color-block，inverse-ink 文字 |

---

## 題目與選項內容組合顯示規則

題目（`questions`）和選項（`question_options`）的 `content`（文字）與 `image_url`（圖片）各自可為 null，形成三種組合。以下規則適用於所有顯示情境（HostLive 大螢幕、Player 手機、QuestionEditor 預覽）。

---

### 題目（Question）顯示規則

#### 純文字（`content != null`，`image_url == null`）

```
Text(content, style: AppTextStyles.displayLg)   // HostLive 大螢幕
Text(content, style: AppTextStyles.headline)     // Player 手機
```

文字置中，行數不限，超過 3 行時字級自動縮小（`FittedBox` 或 `AutoSizeText`）。

#### 純圖片（`content == null`，`image_url != null`）

```
AspectRatio(16/9)
  └─ CachedNetworkImage(fit: BoxFit.contain)
```

圖片佔滿題目區域，無文字標籤。

#### 文字 + 圖片（`content != null`，`image_url != null`）

圖片優先放上方，文字作為說明放下方：

```
Column
  ├─ AspectRatio(16/9)
  │    └─ CachedNetworkImage(fit: BoxFit.contain)
  └─ SizedBox(height: AppSpacing.md)
  └─ Text(content, style: AppTextStyles.headline)   // HostLive
     Text(content, style: AppTextStyles.body)        // Player 手機
```

> 圖片在上的原因：大螢幕場景視覺焦點先落在圖片（例如「猜猜這是誰」），文字提供補充說明。

---

### 選項（Option）顯示規則

以下規則適用於 HostLive 的 2×2 選項 tile 和 Player 的全寬答案按鈕。

#### A/B/C/D 標籤（HostLive 專用）

HostLive 的選項 tile 需顯示 A/B/C/D 標籤，讓玩家知道要按手機上的哪個選項。標籤以 **badge overlay** 方式呈現，疊在 tile 左上角，不佔用內容區版面：

```
Stack
  ├─ [tile 內容（圖片 / 文字）]
  └─ Positioned(top: 8, left: 8)
       └─ Container(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4)
            decoration: BoxDecoration(
              color: AppColors.primary,       // 黑底
              borderRadius: AppRadius.pill,
            )
            child: Text('A', style: AppTextStyles.caption.copyWith(color: AppColors.onPrimary))
          )
```

Player 端的選項按鈕**不顯示** A/B/C/D 標籤（玩家直接點擊，不需對應字母）。

#### 純文字（`text != null`，`image_url == null`）

```
Center
  └─ Padding(all: AppSpacing.md)
       └─ Text(text, style: AppTextStyles.body, textAlign: center)
```

tile 最小高度 **56px**，文字多行時自然撐高。

#### 純圖片（`text == null`，`image_url != null`）

```
AspectRatio(1/1)
  └─ CachedNetworkImage(fit: BoxFit.cover)
```

圖片填滿整個 tile，無文字。tile 高度由 1:1 比例決定。

#### 文字 + 圖片（`text != null`，`image_url != null`）

```
Column
  ├─ Expanded(flex: 3)   // 圖片佔 60%
  │    └─ CachedNetworkImage(fit: BoxFit.cover)
  └─ Container(height: tile_height * 0.4)   // 文字佔 40%
       └─ Center
            └─ Padding(symmetric horizontal: AppSpacing.sm)
                 └─ Text(text, style: AppTextStyles.bodySm, textAlign: center, maxLines: 2)
```

> 實作建議：用固定高度的 `Container`（例如 `160px`）包住整個 tile，再用 `Expanded` 分配比例，避免高度不一致。

---

### 同一題四個選項的高度一致性

同一題的四個選項必須保持相同高度，避免 2×2 grid 排列時大小不一：

- 若四個選項都是純文字 → 高度由最高那個文字框決定（`CrossAxisAlignment.stretch`）
- 若任一選項有圖片 → 整題所有選項統一改用圖文模式的固定高度（建議 `160px`）
- 若全部選項都是純圖片 → 統一 1:1

> 判斷邏輯：渲染前先檢查 `options.any((o) => o.imageUrl != null)`，若為 true 則所有 tile 都採圖文模式高度。

---

### QuestionEditor 預覽一致性

QuestionEditor 的題目和選項預覽採用與 HostLive / Player 相同的顯示規則，不需要另外一套 UI。`playing` 狀態下整個表單為 read-only，此時預覽效果等同 HostLive State B 的題目呈現。

---

## 斷線重連行為

| 情境 | 行為 |
|---|---|
| 玩家重整 / 重新掃碼 | SDK 自動恢復 session，偵測 `players` 表有紀錄 → 跳過暱稱輸入，直接接續當前遊戲狀態 |
| 玩家無痕模式 | session 遺失，視為新玩家，需重新輸入暱稱，原分數無法接續（頁面需顯示警告提示）|
| 主持人重整 | session 恢復，直接回到 `/host/live?room={id}` 的當前狀態 |

---

## Responsive 規則

| 裝置 | 目標頁面 | 說明 |
|---|---|---|
| 桌機（≥960px）| `/host/*`、`/super-admin` | 雙欄版面（題目編輯器）、寬表格 |
| 平板（768–960px）| 所有頁面 | 單欄版面，Nav 轉 hamburger |
| 手機（≤768px）| `/play?room={id}` | 主要目標裝置，全版色塊、全寬 pill 按鈕 |
| 大螢幕投影（≥1280px）| `/host/live?room={id}` | 大字級、QR Code 大尺寸，優先考量可讀性 |

---

## Flutter Design Tokens

### 字型設定

```dart
// pubspec.yaml
// fonts:
//   - family: AppSans   → Google Fonts: Inter (Variable)
//   - family: AppMono   → Google Fonts: JetBrains Mono

// 套件：google_fonts: ^6.x
// 用法：GoogleFonts.inter(...) / GoogleFonts.jetBrainsMono(...)
```

| Token | Flutter 對應 | 值 |
|---|---|---|
| `display-xl` | `TextStyle` | size 86, weight w300 (340≈w300), height 1.00, letterSpacing -1.72, Inter |
| `display-lg` | `TextStyle` | size 64, weight w300, height 1.10, letterSpacing -0.96, Inter |
| `headline` | `TextStyle` | size 26, weight w500 (540≈w500), height 1.35, letterSpacing -0.26, Inter |
| `subhead` | `TextStyle` | size 26, weight w300, height 1.35, letterSpacing -0.26, Inter |
| `card-title` | `TextStyle` | size 24, weight w700, height 1.45, letterSpacing 0, Inter |
| `body-lg` | `TextStyle` | size 20, weight w300, height 1.40, letterSpacing -0.14, Inter |
| `body` | `TextStyle` | size 18, weight w300, height 1.45, letterSpacing -0.26, Inter |
| `body-sm` | `TextStyle` | size 16, weight w300, height 1.45, letterSpacing -0.14, Inter |
| `button` | `TextStyle` | size 20, weight w500 (480≈w500), height 1.40, letterSpacing -0.10, Inter |
| `eyebrow` | `TextStyle` | size 18, weight w400, height 1.30, letterSpacing 0.54, JetBrains Mono |
| `caption` | `TextStyle` | size 12, weight w400, height 1.00, letterSpacing 0.60, JetBrains Mono |

> Inter Variable 的 weight 無法精確對應 figmaSans 的 340/480/540，使用最近的標準值即可。

### 色彩 Tokens

```dart
class AppColors {
  // Core
  static const primary        = Color(0xFF000000);
  static const onPrimary      = Color(0xFFFFFFFF);
  static const canvas         = Color(0xFFFFFFFF);
  static const inverseCanvas  = Color(0xFF000000);
  static const ink            = Color(0xFF000000);
  static const inverseInk     = Color(0xFFFFFFFF);
  static const surfaceSoft    = Color(0xFFF7F7F5);
  static const hairline       = Color(0xFFE6E6E6);
  static const hairlineSoft   = Color(0xFFF1F1F1);

  // Color Blocks
  static const blockLime      = Color(0xFFDCEEB1);
  static const blockLilac     = Color(0xFFC5B0F4);
  static const blockCream     = Color(0xFFF4ECD6);
  static const blockMint      = Color(0xFFC8E6CD);
  static const blockPink      = Color(0xFFEFD4D4);
  static const blockCoral     = Color(0xFFF3C9B6);
  static const blockNavy      = Color(0xFF1F1D3D);

  // Semantic
  static const accentMagenta  = Color(0xFFFF3D8B);
  static const semanticSuccess = Color(0xFF1EA64A);
}
```

### Spacing Tokens

```dart
class AppSpacing {
  static const hair    =  1.0;
  static const xxs     =  4.0;
  static const xs      =  8.0;
  static const sm      = 12.0;
  static const md      = 16.0;
  static const lg      = 24.0;
  static const xl      = 32.0;
  static const xxl     = 48.0;
  static const section = 96.0;
}
```

### Border Radius Tokens

```dart
class AppRadius {
  static const xs   = Radius.circular(2);
  static const sm   = Radius.circular(6);
  static const md   = Radius.circular(8);
  static const lg   = Radius.circular(24);
  static const xl   = Radius.circular(32);
  static const pill = Radius.circular(50);
  static const full = Radius.circular(9999);
}
```

### 共用元件 Flutter 規格

#### button-primary
```dart
ElevatedButton(
  style: ElevatedButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: AppColors.onPrimary,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    shape: const StadiumBorder(),
    textStyle: AppTextStyles.button,
    minimumSize: const Size(0, 44), // 最小觸控高度
  ),
)
```

#### button-secondary
```dart
OutlinedButton(
  style: OutlinedButton.styleFrom(
    foregroundColor: AppColors.ink,
    backgroundColor: AppColors.canvas,
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
    shape: const StadiumBorder(),
    side: BorderSide.none,
    textStyle: AppTextStyles.button,
    minimumSize: const Size(0, 44),
  ),
)
```

#### button-tertiary-text
```dart
TextButton(
  style: TextButton.styleFrom(
    foregroundColor: AppColors.ink,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    shape: const StadiumBorder(),
    textStyle: AppTextStyles.link,
  ),
)
```

#### text-input
```dart
TextField(
  decoration: InputDecoration(
    filled: true,
    fillColor: AppColors.canvas,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.all(AppRadius.md),
      borderSide: const BorderSide(color: AppColors.hairline),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(AppRadius.md),
      borderSide: const BorderSide(color: AppColors.hairline),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(AppRadius.md),
      borderSide: const BorderSide(color: AppColors.primary, width: 2),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(AppRadius.md),
      borderSide: const BorderSide(color: AppColors.blockPink, width: 2),
    ),
  ),
)
```

#### color-block section
```dart
Container(
  width: double.infinity,
  padding: const EdgeInsets.all(AppSpacing.xxl), // 48px
  decoration: BoxDecoration(
    color: AppColors.blockLime, // 依場景替換
    borderRadius: BorderRadius.all(AppRadius.lg),
  ),
)
// 行動端 ≤768px：移除 borderRadius，改為全出血
```

#### 狀態 Chip
```dart
Container(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
  decoration: BoxDecoration(
    color: chipColor, // 依狀態對應 AppColors
    borderRadius: BorderRadius.all(AppRadius.pill),
  ),
  child: Text(label.toUpperCase(), style: AppTextStyles.caption),
)
```

#### pricing-card（房間卡片 / 帳號列表）
```dart
Container(
  padding: const EdgeInsets.all(AppSpacing.lg), // 24px
  decoration: BoxDecoration(
    color: AppColors.canvas,
    borderRadius: BorderRadius.all(AppRadius.lg),
    border: Border.all(color: AppColors.hairline),
  ),
)
```

#### button-secondary-inverse（深色背景上的次要按鈕）

用於 Navy color-block（遊戲結束畫面）上的次要操作，如「返回控制台」。

```dart
OutlinedButton(
  style: OutlinedButton.styleFrom(
    foregroundColor: AppColors.inverseInk,   // 白色文字
    backgroundColor: Colors.transparent,
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
    shape: const StadiumBorder(),
    side: const BorderSide(color: AppColors.inverseInk, width: 1.5), // 白色邊框
    textStyle: AppTextStyles.button,
    minimumSize: const Size(0, 44),
  ),
)
```

> 只在 Navy 色塊（`AppColors.blockNavy`）背景上使用，其他場景一律用 `button-secondary`。

### AppTextStyles 完整定義

```dart
import 'package:google_fonts/google_fonts.dart';

class AppTextStyles {
  static TextStyle get displayXl => GoogleFonts.inter(
    fontSize: 86, fontWeight: FontWeight.w300,
    height: 1.00, letterSpacing: -1.72,
  );
  static TextStyle get displayLg => GoogleFonts.inter(
    fontSize: 64, fontWeight: FontWeight.w300,
    height: 1.10, letterSpacing: -0.96,
  );
  static TextStyle get headline => GoogleFonts.inter(
    fontSize: 26, fontWeight: FontWeight.w500,
    height: 1.35, letterSpacing: -0.26,
  );
  static TextStyle get subhead => GoogleFonts.inter(
    fontSize: 26, fontWeight: FontWeight.w300,
    height: 1.35, letterSpacing: -0.26,
  );
  static TextStyle get cardTitle => GoogleFonts.inter(
    fontSize: 24, fontWeight: FontWeight.w700,
    height: 1.45, letterSpacing: 0,
  );
  static TextStyle get bodyLg => GoogleFonts.inter(
    fontSize: 20, fontWeight: FontWeight.w300,
    height: 1.40, letterSpacing: -0.14,
  );
  static TextStyle get body => GoogleFonts.inter(
    fontSize: 18, fontWeight: FontWeight.w300,
    height: 1.45, letterSpacing: -0.26,
  );
  static TextStyle get bodySm => GoogleFonts.inter(
    fontSize: 16, fontWeight: FontWeight.w300,
    height: 1.45, letterSpacing: -0.14,
  );
  static TextStyle get button => GoogleFonts.inter(
    fontSize: 20, fontWeight: FontWeight.w500,
    height: 1.40, letterSpacing: -0.10,
  );
  static TextStyle get link => GoogleFonts.inter(
    fontSize: 20, fontWeight: FontWeight.w500,
    height: 1.40, letterSpacing: -0.10,
  );
  static TextStyle get eyebrow => GoogleFonts.jetBrainsMono(
    fontSize: 18, fontWeight: FontWeight.w400,
    height: 1.30, letterSpacing: 0.54,
  );
  static TextStyle get caption => GoogleFonts.jetBrainsMono(
    fontSize: 12, fontWeight: FontWeight.w400,
    height: 1.00, letterSpacing: 0.60,
  );
}
```

### ThemeData 設定

```dart
ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.light(
    primary: AppColors.primary,
    onPrimary: AppColors.onPrimary,
    surface: AppColors.canvas,
    onSurface: AppColors.ink,
    outline: AppColors.hairline,
  ),
  scaffoldBackgroundColor: AppColors.canvas,
  fontFamily: GoogleFonts.inter().fontFamily,
  textTheme: TextTheme(
    displayLarge:  AppTextStyles.displayXl,
    displayMedium: AppTextStyles.displayLg,
    headlineMedium: AppTextStyles.headline,
    bodyLarge:  AppTextStyles.bodyLg,
    bodyMedium: AppTextStyles.body,
    bodySmall:  AppTextStyles.bodySm,
    labelLarge: AppTextStyles.button,
  ),
)
```

### 圖片顯示規格

| 位置 | Aspect Ratio | Fit | Placeholder |
|---|---|---|---|
| 題目圖片（Host Live 大螢幕）| 16:9 | `BoxFit.contain` | `surfaceSoft` 背景 + shimmer |
| 題目圖片（Player 手機）| 16:9 | `BoxFit.contain` | `surfaceSoft` 背景 + shimmer |
| 選項圖片 | 1:1 | `BoxFit.cover` | `surfaceSoft` 背景 + shimmer |
| 題目圖片（編輯器預覽）| 16:9 | `BoxFit.contain` | 虛線框 + 上傳圖示 |
| 選項圖片（編輯器預覽）| 1:1 | `BoxFit.cover` | 虛線框 + 上傳圖示 |

> 圖片元件建議使用 `cached_network_image` 套件，搭配 `shimmer` 套件實作載入骨架。

---

## Loading / Empty / Error UI 規則

### Loading 狀態

所有非即時的資料（初次進頁面拉取）統一使用**骨架屏（Shimmer）**，避免 spinner 閃爍。
Supabase Realtime 訂閱中的更新使用 **無動畫直接替換**（資料夠快，不需過渡）。

#### 各頁面 Loading 規格

| 頁面 / 元件 | Loading 呈現 |
|---|---|
| Host Dashboard 房間列表 | 2–3 張骨架 `pricing-card`（hairline 色塊佔位） |
| Super Admin 帳號列表 | 4–5 列骨架 row（hairline 色塊） |
| 題目編輯器左欄 | 4 個骨架題目列 |
| Host Live 等待室玩家列表 | 骨架 chip × 3 |
| Player 等待室（初始化）| Cream color-block 全版 + 中央 `CircularProgressIndicator`（黑色）|
| 圖片 | Shimmer 矩形（依 aspect ratio），載入完成後 fade-in |

```dart
// Shimmer 骨架元件範例
Shimmer.fromColors(
  baseColor: AppColors.hairlineSoft,
  highlightColor: AppColors.canvas,
  child: Container(
    height: 80,
    decoration: BoxDecoration(
      color: AppColors.hairlineSoft,
      borderRadius: BorderRadius.all(AppRadius.lg),
    ),
  ),
)
```

### Empty State 規格

| 頁面 / 情境 | Empty State 呈現 |
|---|---|
| Host Dashboard — 無房間 | 頁面中央：figmaMono eyebrow `NO ROOMS YET` + body `建立第一個房間開始吧` + `button-primary`「建立房間」|
| 題目編輯器 — 題目列表為空 | 左欄中央：figmaMono `NO QUESTIONS` + `button-secondary`「新增第一題」|
| Host Live 等待室 — 玩家為 0 | body-sm `等待賓客掃碼加入...`（不顯示列表區域）|
| Super Admin — 無主持人帳號 | 表格位置改為：figmaMono `NO HOSTS` + `button-primary`「新增主持人」|
| 排行榜（尚無作答資料）| `暫無排名` body-sm（不顯示列表）|

### Error State 規格

#### 全域錯誤（Supabase 連線失敗）

```
畫面頂部顯示 Lime color-block（非 Pink，避免恐慌感）高度 48px banner：
  figmaMono caption: CONNECTION ERROR
  body-sm: 連線中斷，正在重試...
  [button-secondary: 立即重試] (pill)
```

- 使用 `top-snackbar` 或固定 banner，不蓋住整個畫面
- Supabase SDK 自動重連成功後 banner 自動消失

#### 頁面級錯誤（導向錯誤頁）

以下情境導向錯誤頁（inline，不跳轉）：

| 情境 | 錯誤頁內容 |
|---|---|
| Player 進入不存在的 room ID | figmaMono `ROOM NOT FOUND` + body `這個房間不存在或連結已失效` + `button-secondary`「回首頁」（但玩家無首頁，故隱藏此按鈕，只顯示說明文字）|
| Player 進入已 `ended` 的房間 | figmaMono `GAME OVER` + body `這場遊戲已結束，請向主持人確認是否有新場次` |
| Player 進入 `waiting` 房間但暱稱衝突（DB unique 錯誤）| inline 提示在暱稱輸入框下方：body-sm `這個暱稱已被使用，請換一個`（不跳轉）|
| Host 直連 `/host/live?room={id}` 但房間屬於他人 | 導向 `/host/dashboard` + snackbar `無此房間的存取權限` |
| Host 直連 `/host/questions?room={id}` 但房間屬於他人 | 同上 |
| 上傳圖片超過 5MB 或格式不符 | inline 錯誤：body-sm `檔案需為 JPG / PNG / WebP，且不超過 5MB`（不跳轉）|
| 啟動遊戲失敗（已達同時房間數上限）| snackbar（Pink color-block）：`已達同時房間數上限（{N}），請結束其他進行中的房間` |

#### Form 驗證錯誤（inline）

所有表單錯誤顯示在對應欄位下方，使用 `body-sm` + `blockPink` 色文字，input border 切換為 `errorBorder`（Pink 2px border）。不使用 dialog 或 snackbar 處理表單欄位錯誤。

---

## go_router 路由定義與 Redirect Guard

### 路由表

```dart
final router = GoRouter(
  initialLocation: '/host/login',
  redirect: _globalRedirect,
  routes: [
    GoRoute(
      path: '/host/login',
      builder: (context, state) => const LoginPage(),
    ),
    GoRoute(
      path: '/super-admin',
      builder: (context, state) => const SuperAdminPage(),
    ),
    GoRoute(
      path: '/host/dashboard',
      builder: (context, state) => const HostDashboardPage(),
    ),
    GoRoute(
      path: '/host/questions',
      builder: (context, state) {
        final roomId = state.uri.queryParameters['room']!;
        return QuestionEditorPage(roomId: roomId);
      },
    ),
    GoRoute(
      path: '/host/live',
      builder: (context, state) {
        final roomId = state.uri.queryParameters['room']!;
        return HostLivePage(roomId: roomId);
      },
    ),
    GoRoute(
      path: '/play',
      builder: (context, state) {
        final roomId = state.uri.queryParameters['room']!;
        return PlayerPage(roomId: roomId);
      },
    ),
  ],
);
```

### Global Redirect Guard

```dart
Future<String?> _globalRedirect(BuildContext context, GoRouterState state) async {
  final session = Supabase.instance.client.auth.currentSession;
  final path = state.matchedLocation;

  // 未登入 → 只允許 /host/login 與 /play
  final isPublicRoute = path == '/host/login' || path.startsWith('/play');
  if (session == null && !isPublicRoute) {
    return '/host/login';
  }

  // 已登入 → 不允許再進 /host/login
  if (session != null && path == '/host/login') {
    final role = session.user.appMetadata['role'];
    return role == 'super_admin' ? '/super-admin' : '/host/dashboard';
  }

  // super_admin 不允許進入 /host/* 路徑
  if (session != null && path.startsWith('/host/') && path != '/host/login') {
    final role = session.user.appMetadata['role'];
    if (role == 'super_admin') return '/super-admin';
  }

  // 一般 host 不允許進入 /super-admin
  if (session != null && path == '/super-admin') {
    final role = session.user.appMetadata['role'];
    if (role != 'super_admin') return '/host/dashboard';
  }

  return null; // 無需 redirect
}
```

### 各路由 Guard 規則詳細說明

| 路徑 | 未登入 | Host 登入 | Super Admin 登入 |
|---|---|---|---|
| `/host/login` | 允許 | 導向 `/host/dashboard` | 導向 `/super-admin` |
| `/super-admin` | 導向 `/host/login` | 導向 `/host/dashboard` | 允許 |
| `/host/dashboard` | 導向 `/host/login` | 允許 | 導向 `/super-admin` |
| `/host/questions?room={id}` | 導向 `/host/login` | 允許（頁內驗證房間歸屬）| 導向 `/super-admin` |
| `/host/live?room={id}` | 導向 `/host/login` | 允許（頁內驗證房間歸屬）| 導向 `/super-admin` |
| `/play?room={id}` | 允許（執行 signInAnonymously）| 允許 | 允許 |

### `/play` 頁面內部初始化流程

```
進入 /play?room={id}
  │
  ├─ supabase.auth.currentSession == null
  │     └─ signInAnonymously() → 取得 JWT
  │
  ├─ 查詢 rooms 表確認 room 存在
  │     ├─ 不存在 → 顯示 ROOM NOT FOUND 錯誤畫面
  │     └─ status == ended → 顯示 GAME OVER 錯誤畫面
  │
  ├─ 查詢 players 表（auth.uid() + room_id）
  │     ├─ 有紀錄（斷線重連）→ 跳過暱稱輸入，直接進入對應遊戲狀態
  │     └─ 無紀錄（新玩家）→ 顯示暱稱輸入畫面
  │
  └─ 訂閱 rooms 表 Realtime（.eq('id', roomId)）
        → 狀態變化驅動畫面切換
```

### `/host/live` 頁面內部初始化流程

```
進入 /host/live?room={id}
  │
  ├─ 驗證 session（global redirect 已確保已登入）
  │
  ├─ 查詢 rooms 表確認 room.host_id == auth.uid()
  │     └─ 不匹配 → 導向 /host/dashboard + snackbar 錯誤
  │
  ├─ 依 room.status 渲染對應 State（A/B/C/D）
  │
  └─ 訂閱 rooms 表 Realtime（.eq('id', roomId)）
        → 狀態變化驅動畫面切換
        → current_question_id 變更時：
             重設已作答人數為 0
             取消舊 answers 訂閱
             建立新 answers 訂閱（.eq('question_id', newQuestionId)）
```

---

## Countdown Timer 實作規格

### 資料來源

倒數計時不使用 client 本地起始點，以 `rooms.question_started_at`（UTC）為基準計算剩餘秒數。

- `question_started_at` 必須由 **DB Trigger** 自動寫入（在 `rooms.current_question_id` 更新時觸發 `SET question_started_at = now()`），不可由主持人裝置自行決定，避免 client 時鐘偏移影響計時。
- Supabase / Postgres 以 **UTC 絕對時間** 保存；API 傳回格式為 **ISO 8601 timestamp**。
- 不同時區使用者進入同一個 room 時，所有人都以同一個 UTC timestamp 計算倒數，只在「顯示人類可讀時間」時才依 locale / timezone 做轉換。
- **作答是否逾時** 也必須以 server 寫入的 `answered_at` 與 `question_started_at` 比對，不能信任 client 本地時間。

計算方式：

```
remaining = time_limit - (DateTime.now().toUtc() - question_started_at).inMilliseconds / 1000
```

若 `remaining ≤ 0` 則視為倒數結束；秒數文字顯示建議使用 `ceil()`，避免畫面一開始就少 1 秒。

### 更新頻率

- **進度條**：每 **100ms** 更新一次（視覺流暢）
- **秒數文字**：每 **1000ms** 更新一次（避免數字跳動太快）
- 兩者可共用同一個 `Timer.periodic(100ms)` 驅動，秒數文字另做 `ceil(remaining)` 取整

### Riverpod 實作建議

```dart
// 倒數 provider
// question_started_at → rooms 表（Realtime）
// time_limit          → questions 表（currentQuestionProvider fetch 結果）
// 兩者來源不同，須分別 watch
final countdownProvider = StreamProvider.autoDispose<double>((ref) {
  final startedAt = ref.watch(
    roomStateProvider.select((s) => s.questionStartedAt),
  );
  // time_limit 在 questions 表，不在 rooms 表
  final timeLimit = ref.watch(
    currentQuestionProvider.select((q) => q.valueOrNull?.timeLimit),
  );

  if (startedAt == null || timeLimit == null) {
    return Stream.value(0.0);
  }

  return Stream.periodic(const Duration(milliseconds: 100), (_) {
    final elapsed = DateTime.now().toUtc().difference(startedAt).inMilliseconds / 1000;
    final remaining = (timeLimit - elapsed).clamp(0.0, timeLimit.toDouble());
    return remaining;
  });
});

// progress bar 用 (0.0 ~ 1.0)
double get progress => remaining / timeLimit;

// 秒數文字
String get secondsText => remaining.ceil().toString();
```

### 倒數歸零後的 UI 行為

| 角色 | 行為 | 觸發方式 |
|---|---|---|
| Player | 選項按鈕全部鎖定（disabled）| **client 端** `remaining <= 0` 即鎖定，不等待 Realtime |
| Player | 顯示「等待主持人公布答案...」| 同上 |
| Host | 「公布答案」按鈕從 `button-secondary` 切換為 `button-primary` | **client 端** `remaining <= 0` 即切換 |
| Host | 不自動執行任何 DB 操作 | 仍需主持人手動點擊「公布答案」|

> **重要**：倒數歸零是純 UI 行為，DB 不會自動更新 `show_answer`。`answered_at` 超時的懲罰由 DB Trigger 在計分時判定，前端無需處理。

### Countdown Progress Bar 視覺規格

```dart
// 線條式進度條，位於頁面頂部，高度 4px
LinearProgressIndicator(
  value: progress,        // 1.0 → 0.0 隨時間縮減
  backgroundColor: AppColors.hairlineSoft,
  color: _barColor(remaining, timeLimit),
  minHeight: 4,
)

Color _barColor(double remaining, int timeLimit) {
  final ratio = remaining / timeLimit;
  if (ratio > 0.5) return AppColors.primary;       // 黑色：時間充裕
  if (ratio > 0.2) return AppColors.blockCoral;    // 珊瑚：快到了
  return AppColors.blockPink;                      // 粉紅：最後幾秒
}
```

---

## Player 端題目切換資料流

### 問題背景

Player 訂閱的是 `rooms` 表。當 Host 切換到下一題時，`rooms.current_question_id` 改變，但這個 ID 只是一個 UUID — Player 端需要另外 fetch 題目內容（`questions` + `question_options`）才能渲染。

### 完整流程

```
Realtime 收到 rooms 表更新
  │
  ├─ current_question_id 改變
  │     │
  │     ├─ 清空上一題的選擇狀態（selectedOptionId = null）
  │     ├─ 清空上一題的得分顯示
  │     ├─ 重設 countdownProvider（新的 question_started_at + time_limit）
  │     │
  │     └─ fetch questions WHERE id = current_question_id
  │           └─ fetch question_options WHERE question_id = current_question_id
  │                 └─ 渲染題目 + 選項（State C）
  │
  ├─ show_answer 從 false → true
  │     └─ 讀取 rooms.revealed_answer_index
  │           對比 selectedOptionId 對應的 order_num
  │           → 渲染答對/答錯結果（State E）
  │
  └─ status 從 playing → ended
        → 渲染最終排行榜（State F）
```

### Riverpod Provider 結構建議

```dart
// 房間狀態（Realtime 驅動）
final roomStateProvider = StateNotifierProvider<RoomStateNotifier, RoomState>(...);

// 當前題目內容（由 roomState.currentQuestionId 觸發 fetch）
final currentQuestionProvider = FutureProvider.autoDispose<QuestionWithOptions?>((ref) async {
  final questionId = ref.watch(roomStateProvider.select((s) => s.currentQuestionId));
  if (questionId == null) return null;

  final question = await supabase
    .from('questions')
    .select('*, question_options(*)')
    .eq('id', questionId)
    .single();

  return QuestionWithOptions.fromJson(question);
});

// 玩家本題選擇（答題後寫入，題目切換時清空）
// autoDispose 單獨無法在切題時 reset（widget 仍 mounted 時不會觸發 dispose）
// 改用 family 模式：每個 questionId 對應獨立 provider 實例，切題即自動換 key
final selectedOptionProvider =
    StateProvider.autoDispose.family<String?, String>((ref, questionId) {
  return null;
});
// 使用方式：ref.watch(selectedOptionProvider(currentQuestionId))

// 倒數（依賴 roomState 的 questionStartedAt + timeLimit）
final countdownProvider = StreamProvider.autoDispose<double>(...); // 見上方
```

> 選項顯示規則已統一整理至「**題目與選項內容組合顯示規則**」章節，請參閱該章節。
