# 📝 專案規格書：即時互動問答系統 (Live Quiz Web)

## 1. 產品概述 (Product Overview)
*   **專案目標**：打造一個零安裝、低延遲的網頁端即時互動問答系統，適用於約 100 人規模的尾牙、婚禮或派對活動。支援多主辦方（Host）且具備帳號使用期限管理功能。
*   **核心價值**：
    *   **免安裝門檻**：參與者（Player）只需掃描 QR Code 即可透過行動裝置瀏覽器加入。
    *   **極低延遲**：大螢幕與所有參與者手機畫面透過 WebSocket 在 500 毫秒內同步切換。
    *   **維護成本極低**：採用 Serverless / BaaS 架構，免除自行維護伺服器狀態的負擔。
*   **技術選型**：
    *   **前端**：Flutter (編譯為 Flutter Web)
        *   State Management：**Riverpod**
        *   Routing：**go_router**（搭配 Path URL Strategy，移除網址 `#`）
    *   **後端與資料庫**：Supabase (PostgreSQL + Realtime WebSocket + Auth)
*   **部署環境**：Cloudflare Pages / 其他靜態網頁託管服務

---

## 2. 角色定義與使用者旅程 (Roles & User Flow)

本系統包含三種層級的使用者角色：

### 👑 1. 系統管理員 (Super Admin)
*   **定位**：系統擁有者，負責派發帳號給付費客戶或活動承辦人。
*   **身分識別機制**：Super Admin 帳號在 Supabase Auth 建立後，手動在 `auth.users.raw_app_meta_data` 寫入 `{"role": "super_admin"}`。`app_metadata` 只有 service_role key 才能寫入，一般用戶無法自行竄改（不同於 `user_metadata`）。前端登入後讀取 `session.user.app_metadata.role`，依值導向不同頁面。
*   **登入方式**：與 Host 共用 `/host/login` 頁面，登入後依 role 自動導向：
    *   `role = super_admin` → `/super-admin`
    *   其他 → `/host/dashboard`
*   **後台提供以下操作**：
    1.  **建立帳號**：填寫主持人 email、密碼、授權起訖日期（開始日～結束日）、同時房間配額，呼叫 Edge Function 由 service_role key 建立。
    2.  **續約**：更新授權起訖日期（`valid_from` / `valid_until`），同時解除 ban，帳密不變。
    3.  **提前停用**：立即封鎖（ban）指定主持人帳號。
    4.  **查看列表**：檢視所有主持人帳號狀態、授權期間與配額。
    5.  **調整配額**：修改 `max_active_rooms`。
*   **操作安全性**：所有需要 Admin API 的操作（建立帳號、ban/unban）一律透過 **Supabase Edge Function** 執行。Edge Function 收到請求後驗證 JWT 中的 `role` claim，確認為 `super_admin` 才執行，否則回傳 403。`service_role key` 僅存於 Edge Function 環境變數，絕不暴露於前端。
*   **帳號存取控制**：Supabase Auth 僅依 `banned_until` 判斷能否登入，無法直接查詢 `host_accounts`。因此以 `banned_until` 作為唯一登入封鎖機制，由以下兩個環節維護：
    *   **Edge Function 即時同步**：建立或更新 host 時，`applyBanStatus()` 立即依 `valid_from` / `valid_until` 與目前時間比對，決定是否 ban。
    *   **pg_cron 定時同步**（每日 00:00 / 00:05 UTC）：`ban-expired-hosts` 封鎖已過期或尚未到授權開始日的帳號；`unban-active-hosts` 自動解封已進入授權期的帳號。

### 🎤 2. 主持人 (Host)
*   **定位**：活動主辦方（如婚顧、尾牙主持），負責建立題庫與控制現場流程。
*   **流程**：
    1. 進入 `/host/login` 以 email / 密碼登入，由 Supabase Auth 驗證並自動檢查帳號是否已被封鎖（即是否過期）。
    2. **Dashboard 管理房間**：檢視房間列表、狀態（`waiting` / `playing` / `ended`）、已結束時間；`waiting` / `ended` 房間可在二次確認後刪除，`ended` / `playing` 房間停用 `Manage questions`。
    3. **建立題庫**：新增問題、四個選項、正確答案與作答秒數限制，Question Editor 會直接預覽題目圖與選項圖，且在不可編輯狀態以明確 disabled 樣式顯示。
    4. **啟動遊戲**：系統產生一組專屬 `Room ID` 與 `QR Code`，供大螢幕投射。
    5. **現場控制**：顯示目前題目與選項預覽（含圖片）與同步倒數，點擊「下一題」、「公布答案」即時推播狀態給所有玩家；若已到最後一題，揭曉答案後停用 `Next question`，遊戲結束後停用 `End game`。

### 📱 3. 玩家 (Player)
*   **定位**：現場賓客，純參與者。
*   **身分機制**：使用 **Supabase Anonymous Auth**。玩家掃碼進入時，系統自動呼叫 `supabase.auth.signInAnonymously()` 取得真實的 JWT token，RLS 以 `auth.uid()` 驗證身分。Token 持久化存於瀏覽器，重整後自動恢復，不依賴自行管理的 UUID。
*   **流程**：
    1. 掃描 QR Code 進入 `/play?room={room_id}`，無需主持人審核，直接進入等待室。
    2. 自動執行匿名登入，取得 JWT token。
    3. 系統檢查房間狀態，若合法（非 `ended`）則進入。
    4. 輸入「暱稱」，系統檢查同一房間內是否重複，重複則提示更換。
    5. 以 `auth.uid()` 作為 player id 寫入 `players` 表。
    6. 畫面隨 Host 控制自動切換（顯示選項、鎖定作答、公布對錯與個人積分）。
*   **斷線重連**：玩家重整或重新掃碼後，SDK 自動恢復 session，系統偵測到 `players` 表已有紀錄，跳過暱稱輸入頁，直接以原暱稱接續當前遊戲狀態，分數完整保留。
*   **注意事項**：建議賓客不要使用**無痕模式**開啟，否則瀏覽器清除資料後 session 遺失，將視為新玩家重新加入，原分數無法接續。

---

## 3. 資料庫綱要 (Database Schema - Supabase)

採用關聯式設計，搭配 Supabase Realtime 進行狀態廣播。

### `host_accounts` (主持人帳號 metadata)
> Supabase Auth 負責帳密與 session 管理；此表僅存業務相關欄位，以 `auth.users.id` 作為外鍵關聯。

| 欄位名稱 | 資料型別 | 說明 |
| :--- | :--- | :--- |
| `id` | UUID (PK, FK → auth.users) | 對應 Supabase Auth 的 user id |
| `display_name` | String | 主持人顯示名稱 |
| `valid_from` | Timestamp | **授權開始日**（當日 00:00:00 UTC），開始前帳號不可登入 |
| `valid_until` | Timestamp | **授權結束日**（當日 23:59:59 UTC），到期由 pg_cron 自動封鎖 |
| `max_active_rooms` | Integer | **同時可開啟的房間數上限**，預設為 1，Super Admin 可依方案調整 |
| `created_at` | Timestamp | 建立時間 |

### `rooms` (遊戲室狀態)
| 欄位名稱 | 資料型別 | 說明 |
| :--- | :--- | :--- |
| `id` | UUID (PK) | 房間專屬 ID (用於 URL 與 QR Code) |
| `host_id` | UUID (FK) | 關聯至 `host_accounts.id` |
| `status` | Enum | `waiting` (等待中), `playing` (進行中), `ended` (已結束) |
| `current_question_id` | UUID | **[Realtime]** 目前正在進行的題目 ID，Trigger 確保必屬於本房間 |
| `question_started_at` | Timestamp | **[Realtime]** 本題開始時間，所有 client 以此計算剩餘秒數，確保倒數同步 |
| `show_answer` | Boolean | **[Realtime]** 是否已公布答案 |
| `revealed_answer_index` | Integer (nullable) | **[Realtime]** 主持人公布答案時寫入正確選項索引（0~3）；平時為 null |
| `total_questions` | Integer | 此房間題目總數，**由 Trigger 即時維護**（題目新增 +1，刪除 -1），玩家在等待室即可看到正確題數 |
| `ended_at` | Timestamp (nullable) | 遊戲結束時間，由 Trigger 自動寫入；**資料清理排程以此欄位判斷「結束超過 30 天」**，比 `created_at` 準確 |

### `questions` (題庫)
| 欄位名稱 | 資料型別 | 說明 |
| :--- | :--- | :--- |
| `id` | UUID (PK) | 題目 ID |
| `room_id` | UUID (FK) | 關聯至特定房間 |
| `content` | Text (nullable) | 題目文字（純圖片題可為 null） |
| `image_url` | Text (nullable) | 題目圖片 URL（存於 Supabase Storage） |
| `time_limit` | Integer | 作答秒數限制（預設 30 秒） |
| `order_num` | Integer | 題目播放順序 |

> `content` 與 `image_url` 至少一個有值（DB check constraint 保證）。

### `question_options` (選項 - 支援圖文)
> 選項從 JSONB 欄位改為獨立資料表，支援圖文混合，並可透過 FK cascade delete 自動清理。

| 欄位名稱 | 資料型別 | 說明 |
| :--- | :--- | :--- |
| `id` | UUID (PK) | 選項 ID |
| `question_id` | UUID (FK, cascade delete) | 關聯至題目 |
| `order_num` | Integer | 選項顯示順序（0~3） |
| `text` | Text (nullable) | 選項文字 |
| `image_url` | Text (nullable) | 選項圖片 URL（存於 Supabase Storage） |

> `text` 與 `image_url` 至少一個有值（DB check constraint 保證）。

### `question_answers` (正確答案 - 獨立資安隔離)
> `correct_option_id` 改為指向 `question_options.id`（而非 index），調整選項順序後答案仍正確。

| 欄位名稱 | 資料型別 | 說明 |
| :--- | :--- | :--- |
| `question_id` | UUID (PK, FK) | 對應題目 |
| `correct_option_id` | UUID (FK → question_options.id) | 正確選項的 ID |

### `players` (玩家狀態與計分)
| 欄位名稱 | 資料型別 | 說明 |
| :--- | :--- | :--- |
| `id` | UUID (PK, FK → auth.users) | 對應 Supabase Anonymous Auth 的 `auth.uid()`，RLS 以此驗證身分 |
| `room_id` | UUID (FK) | 關聯至特定房間 |
| `nickname` | String | 玩家顯示名稱 |
| `score` | Integer | 累積總分（由每題 `answers` 彙總計算） |

> `(room_id, nickname)` 設有 unique constraint，同一房間內暱稱不可重複，DB 層強制。

### `answers` (作答紀錄)
> **為何需要此表**：`players.score` 為快取用途；`answers` 才是 source of truth，用於重算分數、除錯與賽後數據分析（例如：哪題答錯最多人）。

| 欄位名稱 | 資料型別 | 說明 |
| :--- | :--- | :--- |
| `id` | UUID (PK) | 紀錄 ID |
| `player_id` | UUID (FK) | 關聯至 `players.id` |
| `question_id` | UUID (FK) | 關聯至 `questions.id` |
| `chosen_option_id` | UUID (FK → question_options.id) | 玩家選擇的選項 ID |
| `is_correct` | Boolean | 是否答對 |
| `answered_at` | Timestamp | 作答時間（用於計算速度加分） |

---

## 3.1 Supabase Storage 規劃

圖片存於 Supabase Storage，bucket 名稱為 `quiz-media`，路徑規範如下：

```
quiz-media/
  {host_id}/{room_id}/{question_id}/question.jpg    ← 題目圖片
  {host_id}/{room_id}/{question_id}/option_0.jpg    ← 選項圖片
  {host_id}/{room_id}/{question_id}/option_1.jpg
  {host_id}/{room_id}/{question_id}/option_2.jpg
  {host_id}/{room_id}/{question_id}/option_3.jpg
```

**圖片上傳規格：**
- 單檔上限：**5MB**
- 支援格式：**jpg / png / webp**（`image/jpeg`、`image/png`、`image/webp`）
- 驗證方式：前端上傳前先做 MIME type 與檔案大小檢查，Storage bucket 設定同步限制

**Storage RLS：**
- Host：可上傳/刪除自己 host_id 路徑下的檔案
- Player：public read（讀取題目圖片）

---

## 3.2 Edge Function 規格

### `cleanup-old-rooms`
*   **觸發方式**：pg_cron 每週日 02:00 UTC 呼叫
*   **驗證**：驗證 Authorization header 含有效的 service_role key
*   **執行步驟**：
    1.  查詢 `ended_at < now() - interval '30 days'` 的 rooms（含 `host_id`）
    2.  逐一呼叫 Supabase Storage API 刪除 `{host_id}/{room_id}/` 路徑下所有檔案
    3.  執行 `delete from rooms where id = ...`（cascade 自動清 questions / players / answers）
*   **錯誤處理**：單一房間清理失敗時記錄 log，繼續處理下一筆，不中斷整批清理

### `admin-action`
*   **觸發方式**：Super Admin 前端呼叫
*   **驗證**：解析 JWT，確認 `app_metadata.role = 'super_admin'`（`app_metadata` 只有 service_role key 可寫，無法被用戶竄改），否則回傳 403
*   **支援動作**（由 request body `action` 欄位指定）：

| action | 說明 |
| :--- | :--- |
| `list_hosts` | 讀取所有 `host_accounts` 列表（含狀態、授權期間、配額）|
| `create_host` | 建立主持人帳號（email / password / valid_from / valid_until / max_active_rooms）|
| `ban_host` | 封鎖指定 host（`banned_until = 'infinity'`）|
| `unban_host` | 解除封鎖（`banned_until = null`）|
| `update_quota` | 更新 `max_active_rooms` |

---

## 4. 主持人帳號生命週期 (Host Account Lifecycle)

```
Super Admin 建立帳號（呼叫 Supabase Auth Admin API）
設定 valid_from、valid_until、max_active_rooms
    ↓
valid_from 到達前：帳號處於 PENDING 狀態，尚不可登入
    ↓
valid_from 到達後：主持人正常登入使用（帳密由 Supabase Auth 管理）
    ↓
valid_until 到期 → pg_cron 每日自動設 banned_until = 'infinity'
    ↓
主持人嘗試登入 → Supabase Auth 直接回傳封鎖錯誤
    ↓
主持人回來續約
    ↓
Super Admin 更新 valid_from + valid_until + 解除 ban（banned_until = null）
    ↓
主持人繼續使用（帳密完全不變）
```

### pg_cron 自動封鎖 / 解封排程
```sql
-- 每日 00:00 UTC：封鎖已過期 或 尚未到授權開始日 的帳號
select cron.schedule(
  'ban-expired-hosts',
  '0 0 * * *',
  $$
    update auth.users
    set banned_until = 'infinity'
    where id in (
      select id from host_accounts
      where valid_until < now() or valid_from > now()
    )
    and (banned_until is null or banned_until <> 'infinity'::timestamptz);
  $$
);

-- 每日 00:05 UTC：自動解封已進入授權期的帳號（valid_from 到達後無需人工操作）
select cron.schedule(
  'unban-active-hosts',
  '5 0 * * *',
  $$
    update auth.users
    set banned_until = null
    where id in (
      select id from host_accounts
      where valid_from <= now() and valid_until >= now()
    )
    and banned_until = 'infinity'::timestamptz;
  $$
);
```

### 同時房間數限制（DB Trigger）

當主持人嘗試將房間狀態更新為 `playing` 時，Trigger 檢查目前已有幾個 `playing` 的房間，若達到 `max_active_rooms` 上限則拋出錯誤，拒絕操作。此限制在 DB 層強制，無法被前端繞過。

```sql
-- 觸發時機：rooms.status 更新為 'playing' 之前
CREATE OR REPLACE FUNCTION check_max_active_rooms()
RETURNS TRIGGER AS $$
DECLARE
  active_count INTEGER;
  max_rooms INTEGER;
BEGIN
  SELECT COUNT(*) INTO active_count
  FROM rooms
  WHERE host_id = NEW.host_id
    AND status = 'playing'
    AND id <> NEW.id;   -- 排除自身，避免重複計算

  SELECT max_active_rooms INTO max_rooms
  FROM host_accounts WHERE id = NEW.host_id;

  IF active_count >= max_rooms THEN
    RAISE EXCEPTION '已達同時房間數上限（%）', max_rooms;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = public;
```

---

## 5. 計分規則 (Scoring Rules)

採用**固定分 + 速度加分**的混合機制，兼顧公平性與現場刺激感：

| 條件 | 分數 |
| :--- | :--- |
| 答對（任何時間內） | 基礎 **1000 分** |
| 速度加分（答對才計）| 剩餘時間比例 × 500 分（最高 +500）|
| 答錯或逾時未作答 | **0 分** |

**速度加分公式**：
```
speed_bonus = floor((remaining_seconds / time_limit) × 500)
total_score_for_question = 1000 + speed_bonus
```

**逾時答案處理**：`answered_at > question_started_at + time_limit` 的作答視為無效，`is_correct = false`、`score = 0`，Flutter 端鎖定按鈕為第一道防線，DB 的 `answered_at` 為最終裁定依據。

**分數更新時機**：每題公布答案（`show_answer = true`）後，由 Supabase Database Function（Trigger）自動計算並累加至 `players.score`，不依賴 client 端計算，確保分數無法被竄改。

---

## 6. 公布答案資料流 (Answer Reveal Flow)

```
主持人按「公布答案」
    ↓
同時更新 rooms 兩個欄位：
  show_answer = true
  revealed_answer_index = 對應選項的 order_num
  （從 question_answers join question_options 查詢後寫入）
    ↓
Realtime 廣播 rooms 表變更給所有訂閱玩家
    ↓
玩家 client 收到更新：
  讀取 revealed_answer_index 對比自己選的選項 order_num
  顯示對錯結果
    ↓
DB Trigger 依 question_answers.correct_option_id 比對
各玩家 answers.chosen_option_id，自動計算得分並更新 players.score
    ↓
排行榜即時刷新
```

> **安全性說明**：玩家始終無法讀取 `question_answers` 表。`revealed_answer_index` 是主持人主動揭露後才寫入，在此之前值為 `null`，玩家無從得知正確答案。

---

## 6.1 遊戲狀態機 (Game State Machine)

前端所有畫面切換以 `rooms` 表的欄位組合為唯一依據，不依賴 client 本地狀態：

| 狀態名稱 | 觸發條件 | 玩家畫面 | 主持人畫面 |
| :--- | :--- | :--- | :--- |
| **等待中** | `status = waiting` | 等待室（顯示共 N 題、已加入人數）| QR Code + 玩家列表 |
| **題目顯示中** | `status = playing` + `current_question_id != null` + `show_answer = false` | 題目 + 選項 + 倒數計時 | 題目預覽 + 已答人數 |
| **作答截止** | 倒數歸零（client 計算）| 選項鎖定，等待公布 | 「公布答案」按鈕 |
| **公布答案** | `show_answer = true` | 顯示對錯 + 本題得分 + 累積分數 | 排行榜（前五名）+ 「下一題 / 結束」|
| **遊戲結束** | `status = ended` | 最終排行榜 | 最終排行榜 |

---

## 6.2 產品規則定義 (Product Rules)

以下規則已明確定義，開發時直接照此實作，不需另行判斷：

| 規則項目 | 決定 |
| :--- | :--- |
| 同房間暱稱重複 | ❌ 不允許，DB unique constraint 擋下，前端顯示友善提示 |
| 斷線重連暱稱 | 自動沿用原暱稱，跳過輸入頁，直接接續分數 |
| 玩家進房需審核 | ❌ 不需要，掃碼直接進等待室 |
| 進行中修改題目 | ❌ 完全鎖定，`status = playing` 時 Host 端題庫為 read-only |
| 玩家可讀題目範圍 | 僅限當前題目（RLS 限制），無法預先抓取整份題庫 |
| 等待室顯示題數 | ✅ 顯示「共 N 題」，由 Trigger 即時維護（題目增刪時自動同步），**waiting 狀態即可正確顯示** |

---

## 7. 系統權限與安全策略 (RLS & Security)

利用 PostgreSQL 的 Row Level Security (RLS) 保護資料安全：

1.  **Super Admin**：具備 `host_accounts` 完全 CRUD 權限（含 `max_active_rooms` 調整）；透過 Supabase Auth Admin API（service_role key）管理 auth.users，此 key 僅存於後端環境變數，絕不暴露於前端。
2.  **Host**：
    *   僅能操作隸屬於自己 `host_id` 的 `rooms`、`questions`、`question_options`、`question_answers`。
    *   可讀取自己房間的 `players`（等待室玩家列表、作答人數、排行榜）。
    *   帳號封鎖（ban）由 Supabase Auth 層攔截，無需額外 Middleware。
    *   Storage：只能上傳/刪除自己 `host_id` 路徑下的圖片。
3.  **Player（Supabase Anonymous Auth）**：
    *   玩家透過 `signInAnonymously()` 取得 JWT，RLS 以 `auth.uid()` 驗證身分，無法偽造或竄改他人資料。
    *   對 `rooms` 表：**全域 Read-only**（玩家加入前需先確認房間存在，此時尚無 `players` 紀錄可過濾，保持全域可讀為刻意設計）。
    *   對 `questions` 表：**僅能讀取「自己已加入的房間」的當前題目**，透過 `get_my_room_id()` helper function 確認房間歸屬，無法讀到其他房間的題目。
    *   對 `question_options` 表：**同上**，僅限自己房間當前題目的選項。
    *   對 `question_answers` 表：**無任何讀取權限**。
    *   對 `players` 表：僅能讀取**同一房間**的玩家紀錄（排行榜用），透過 `get_my_room_id()` 避免 policy 自我引用遞迴；insert/update 限自己（`id = auth.uid()`）。
    *   對 `answers` 表：僅能 `Insert` 自己的作答紀錄，且每題只能寫入一筆；`Select` 限自己的紀錄。
    *   Storage：public read（讀取題目與選項圖片）。

> **RLS 實作注意**：`players` policy 若直接在自身查詢自身會造成 PostgreSQL RLS 遞迴錯誤。解法是建立 `get_my_room_id()` `SECURITY DEFINER` function，以定義者權限繞過 RLS 執行查詢，所有依賴 room membership 的 policy 統一呼叫此 function。

---

## 8. UI/UX 與前端路由設計

### 8.1 視覺風格
*   採用**極簡工程師風格 (Minimalist Engineer Style)**。
*   以**淺色 / light palette** 為主，提升手機與投影場景的可讀性，避免深色主題下文字與操作元件不清楚。
*   著重幾何形狀、清楚層次與一致的 disabled button 視覺規則，去除多餘的裝飾性動畫。

### 8.2 路由表 (Routes)
*   `/host/login` - 共用登入頁（Host 與 Super Admin 共用，登入後依 role 導向）
*   `/super-admin` - 系統管理後台（建立 / 續約 / 停用 / 列表 / 調整配額）
*   `/host/dashboard` - 主持人控制台（管理題庫、產生房間）
*   `/host/live?room={id}` - 現場大螢幕播放與控制頁面
*   `/play?room={id}` - 玩家行動端入口

---

## 9. 開發與部署注意事項

1.  **倒數計時同步**：倒數不依賴 client 本地 timer 起始點，而是從 `rooms.question_started_at` 計算剩餘秒數，確保晚加入的玩家與早加入的玩家看到相同進度。
2.  **換答案（倒數結束前允許）**：玩家在倒數結束前可重新選擇其他選項。DB 寫入改用 **UPSERT**：
    ```sql
    INSERT INTO answers (player_id, question_id, chosen_option_id, answered_at)
    VALUES (...)
    ON CONFLICT (player_id, question_id)
    DO UPDATE SET
      chosen_option_id = EXCLUDED.chosen_option_id,
      answered_at      = EXCLUDED.answered_at;
    ```
    倒數歸零後 Flutter 端鎖定所有按鈕（第一道防線）；DB Trigger 在計分時以 `answered_at` 裁定是否逾時（最終裁定），超時的作答即使透過 UPSERT 寫入也判為 0 分。
3.  **斷線重連機制**：玩家使用 Anonymous Auth，JWT token 由 Supabase SDK 自動持久化於瀏覽器，重整後呼叫 `supabase.auth.getSession()` 即可恢復身分，靜默重新拉取當前 `rooms` 狀態，無需手動管理 LocalStorage。
4.  **答案安全性**：`question_answers` 儲存 `correct_option_id`，Player 無 RLS 讀取權限。公布答案時透過 `rooms.revealed_answer_index` 揭露，由主持人控制時機。
5.  **分數防竄改**：得分由 DB Trigger 計算，client 端不參與計分邏輯，杜絕透過修改請求竄改分數的可能。逾時作答（`answered_at > question_started_at + time_limit`）在 Trigger 內強制判為 0 分，即使 client 端未鎖定也無效。
6.  **Storage 孤兒檔案**：`delete from rooms` 不會自動清除 Storage 圖片。無論是 Host 手動刪除房間，或 pg_cron 清理舊房間資料，都必須先刪對應路徑（`{host_id}/{room_id}/...`）的圖片，再執行 DB 刪除。清理條件以 `rooms.ended_at` 判斷，非 `created_at`。
7.  **題庫鎖定**：`rooms.status = playing` 後，Host 端題庫改為 read-only（前端控制），同時 DB 層 Trigger 擋下對 `questions` / `question_options` 的 update/delete，雙重保護。
8.  **Realtime 訂閱務必加 filter**：Flutter 端訂閱 `rooms`、`players` 等表時，必須加上 `.eq('id', roomId)` 或 `.eq('room_id', roomId)` 過濾，否則會收到全站廣播。`answers` 表無 `room_id` 欄位，Host 訂閱時需改用 `.eq('question_id', currentQuestionId)` 過濾；**每次 Host 切換題目（`current_question_id` 變更）時，必須取消舊訂閱、建立新訂閱，並將已作答人數重設為 0**。
9.  **Flutter Path URL Strategy**：Flutter Web 預設使用 Hash Routing（`/#/play?room=...`），QR Code 較醜且部分瀏覽器相容性差。專案初始化時須啟用 **Path URL Strategy**（移除 `#`），讓網址保持乾淨的 `/play?room=...` 格式。
10. **pg_net extension**：pg_cron 排程中使用 `net.http_post` 呼叫 Edge Function，需在 Supabase 啟用 `pg_net` extension，並在 Dashboard > Settings > Vault 設定 `app.supabase_functions_url` 與 `app.service_role_key` 環境變數。
11. **SECURITY DEFINER function 的 search_path 固定**：所有 `SECURITY DEFINER` function（`get_my_room_id`、`check_max_active_rooms`、`calculate_scores_on_reveal`）必須加上 `SET search_path = public`，防止攻擊者透過修改 session search_path 指向偽造的 table，繞過 RLS 驗證邏輯。
12. **Schema Migration 管理**：正式上線後，所有 schema 變更須透過 Supabase CLI 產生 migration 檔案（`supabase migration new`）並納入 Git 版控，禁止直接在 Dashboard 手動修改 schema。初始 schema 以 `initial_schema.sql` 為準。
13. **資料清理 (Data Retention)**：pg_cron 每週清理 `ended_at < now() - interval '30 days'` 的歷史房間，清理順序：① Edge Function 刪 Storage 圖片 → ② 刪 rooms（cascade 自動清 questions / players / answers）。
14. **Flutter Web 效能**：上線前需在低階 Android 裝置（目標：Android 8 以上）實測 100 人同時連線的 Realtime 表現，UI 動畫建議保持簡單以確保流暢度。
