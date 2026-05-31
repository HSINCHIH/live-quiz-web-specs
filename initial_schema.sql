-- ============================================================
-- Live Quiz Web — Initial Schema
-- 版本：v1.3
-- 說明：請在 Supabase SQL Editor 執行此檔案。
--       正式上線後所有 schema 變更請改用 migration 檔案管理。
--
-- 執行前請確認以下設定已完成：
--   1. Supabase Dashboard > Extensions 啟用 pg_cron、pg_net
--   2. Dashboard > Settings > Vault 新增兩個 secret：
--        app.supabase_functions_url = https://<project>.supabase.co/functions/v1
--        app.service_role_key       = <your service role key>
-- ============================================================


-- ============================================================
-- Extensions
-- ============================================================

create extension if not exists "pgcrypto";
create extension if not exists "pg_cron";
create extension if not exists "pg_net";   -- Edge Function 呼叫用


-- ============================================================
-- ENUM Types
-- ============================================================

create type room_status as enum ('waiting', 'playing', 'ended');


-- ============================================================
-- Tables
-- ============================================================

-- ------------------------------------------------------------
-- host_accounts
-- ------------------------------------------------------------
create table host_accounts (
  id                uuid        primary key references auth.users(id) on delete cascade,
  display_name      text        not null,
  valid_from        timestamptz not null default now(),
  valid_until       timestamptz not null,
  max_active_rooms  integer     not null default 1 check (max_active_rooms >= 1),
  created_at        timestamptz not null default now()
);


-- ------------------------------------------------------------
-- rooms
-- ------------------------------------------------------------
create table rooms (
  id                    uuid        primary key default gen_random_uuid(),
  host_id               uuid        not null references host_accounts(id) on delete cascade,
  status                room_status not null default 'waiting',
  current_question_id   uuid,                  -- FK 補在下方（避免循環依賴）
  question_started_at   timestamptz,
  show_answer           boolean     not null default false,
  revealed_answer_index integer     check (revealed_answer_index between 0 and 3),
  total_questions       integer     not null default 0,
  ended_at              timestamptz,           -- status = ended 時由 Trigger 自動寫入
  created_at            timestamptz not null default now()
);

comment on column rooms.total_questions       is '由 Trigger sync_total_questions 即時維護（題目 INSERT +1，DELETE -1），waiting 狀態即可正確顯示，無需開始遊戲時快照';
comment on column rooms.ended_at              is 'status 變為 ended 時由 Trigger 寫入；資料清理排程以此欄位判斷';
comment on column rooms.question_started_at   is '[Realtime] 本題開始時間，所有 client 以此計算倒數';
comment on column rooms.revealed_answer_index is '[Realtime] 公布答案後才寫入（0~3），平時為 null';


-- ------------------------------------------------------------
-- questions
-- ------------------------------------------------------------
create table questions (
  id          uuid        primary key default gen_random_uuid(),
  room_id     uuid        not null references rooms(id) on delete cascade,
  content     text,
  image_url   text,
  time_limit  integer     not null default 30 check (time_limit > 0),
  order_num   integer     not null,
  created_at  timestamptz not null default now(),

  constraint question_has_content check (
    content is not null or image_url is not null
  )
);


-- ------------------------------------------------------------
-- question_options
-- ------------------------------------------------------------
create table question_options (
  id           uuid    primary key default gen_random_uuid(),
  question_id  uuid    not null references questions(id) on delete cascade,
  order_num    integer not null check (order_num between 0 and 3),
  text         text,
  image_url    text,

  unique (question_id, order_num),

  constraint option_has_content check (
    text is not null or image_url is not null
  )
);


-- ------------------------------------------------------------
-- question_answers（正確答案，Player 無讀取權限）
-- ------------------------------------------------------------
create table question_answers (
  question_id        uuid primary key references questions(id) on delete cascade,
  correct_option_id  uuid not null references question_options(id) on delete cascade
);


-- ------------------------------------------------------------
-- rooms.current_question_id FK（建表後補上）
-- ------------------------------------------------------------
alter table rooms
  add constraint rooms_current_question_id_fkey
  foreign key (current_question_id)
  references questions(id)
  on delete set null;


-- ------------------------------------------------------------
-- players
-- unique(room_id, nickname)：同一房間暱稱不可重複
-- ------------------------------------------------------------
create table players (
  id          uuid        primary key references auth.users(id) on delete cascade,
  room_id     uuid        not null references rooms(id) on delete cascade,
  nickname    text        not null,
  score       integer     not null default 0,
  joined_at   timestamptz not null default now(),

  unique (room_id, nickname)
);


-- ------------------------------------------------------------
-- answers
-- unique(player_id, question_id)：每題只能作答一次
-- ------------------------------------------------------------
create table answers (
  id                uuid        primary key default gen_random_uuid(),
  player_id         uuid        not null references players(id) on delete cascade,
  question_id       uuid        not null references questions(id) on delete cascade,
  chosen_option_id  uuid        not null references question_options(id) on delete cascade,
  is_correct        boolean     not null default false,
  answered_at       timestamptz not null default now(),

  unique (player_id, question_id)
);


-- ============================================================
-- Indexes
-- ============================================================

create index on rooms (host_id);
create index on rooms (status);
create index on rooms (ended_at);              -- 清理排程查詢用
create index on questions (room_id, order_num);
create index on question_options (question_id, order_num);
create index on players (room_id);
create index on players (room_id, nickname);
create index on answers (player_id);
create index on answers (question_id);


-- ============================================================
-- Supabase Realtime
-- ============================================================

alter publication supabase_realtime add table rooms;
alter publication supabase_realtime add table players;
alter publication supabase_realtime add table answers;  -- Host 即時顯示已作答人數用


-- ============================================================
-- Row Level Security (RLS)
-- ============================================================

alter table host_accounts     enable row level security;
alter table rooms             enable row level security;
alter table questions         enable row level security;
alter table question_options  enable row level security;
alter table question_answers  enable row level security;
alter table players           enable row level security;
alter table answers           enable row level security;


-- ------------------------------------------------------------
-- Helper Function：取得當前玩家所在的 room_id
-- SECURITY DEFINER：以定義者權限執行，繞過 RLS 遞迴問題
-- 用途：players policy 自我引用、questions/question_options
--       依賴 players 判斷 room membership 時呼叫此 function
-- ------------------------------------------------------------
create or replace function get_my_room_id()
returns uuid as $$
  select room_id from players where id = auth.uid() limit 1;
$$ language sql security definer stable
   set search_path = public;


-- --- host_accounts ---
create policy "host can read own account"
  on host_accounts for select
  using (id = auth.uid());


-- --- rooms ---
create policy "host can manage own rooms"
  on rooms for all
  using (host_id = auth.uid());

-- 全域可讀：玩家加入前需先確認房間存在，此時尚無 players 紀錄可過濾
create policy "player can read rooms"
  on rooms for select
  using (true);


-- --- questions ---
create policy "host can manage own questions"
  on questions for all
  using (
    room_id in (select id from rooms where host_id = auth.uid())
  );

-- Player 只能讀取「自己已加入的房間」的當前題目
-- 透過 get_my_room_id() 避免直接 join players 造成 RLS 遞迴
create policy "player can read current question only"
  on questions for select
  using (
    room_id = get_my_room_id()
    and id = (
      select current_question_id from rooms
      where id = questions.room_id
        and status = 'playing'
    )
  );


-- --- question_options ---
create policy "host can manage own options"
  on question_options for all
  using (
    question_id in (
      select q.id from questions q
      join rooms r on r.id = q.room_id
      where r.host_id = auth.uid()
    )
  );

-- Player 只能讀取「自己已加入的房間」的當前題目選項
create policy "player can read current question options only"
  on question_options for select
  using (
    question_id = (
      select current_question_id from rooms
      where id = get_my_room_id()
        and status = 'playing'
    )
  );


-- --- question_answers ---
create policy "host can manage own answer keys"
  on question_answers for all
  using (
    question_id in (
      select q.id from questions q
      join rooms r on r.id = q.room_id
      where r.host_id = auth.uid()
    )
  );

-- Player：無任何存取政策（intentionally no player policy）


-- --- players ---
create policy "player can insert self"
  on players for insert
  with check (id = auth.uid());

create policy "player can update self"
  on players for update
  using (id = auth.uid());

-- 透過 get_my_room_id() 避免 players policy 自我引用造成 RLS 遞迴
create policy "players in same room can read each other"
  on players for select
  using (room_id = get_my_room_id());

-- Host 可讀取自己房間的玩家（等待室列表、作答人數、排行榜）
create policy "host can read own room players"
  on players for select
  using (
    room_id in (select id from rooms where host_id = auth.uid())
  );


-- --- answers ---
create policy "player can insert own answer"
  on answers for insert
  with check (player_id = auth.uid());

create policy "player can read own answer"
  on answers for select
  using (player_id = auth.uid());

create policy "player can update own answer"
  on answers for update
  using (player_id = auth.uid())
  with check (player_id = auth.uid());

create policy "host can read room answers"
  on answers for select
  using (
    question_id in (
      select q.id from questions q
      join rooms r on r.id = q.room_id
      where r.host_id = auth.uid()
    )
  );


-- ============================================================
-- Triggers
-- ============================================================

-- ------------------------------------------------------------
-- 1. current_question_id 必須屬於同一房間
-- ------------------------------------------------------------
create or replace function validate_current_question()
returns trigger as $$
begin
  if NEW.current_question_id is not null then
    if not exists (
      select 1 from questions
      where id = NEW.current_question_id
        and room_id = NEW.id
    ) then
      raise exception 'current_question_id 不屬於此房間的題目';
    end if;
  end if;
  return NEW;
end;
$$ language plpgsql;

create trigger trg_validate_current_question
  before insert or update on rooms
  for each row execute function validate_current_question();


-- ------------------------------------------------------------
-- 2. status 變為 ended 時自動寫入 ended_at
-- ------------------------------------------------------------
create or replace function set_ended_at()
returns trigger as $$
begin
  if NEW.status = 'ended' and OLD.status <> 'ended' then
    NEW.ended_at := now();
  end if;
  return NEW;
end;
$$ language plpgsql;

create trigger trg_set_ended_at
  before update on rooms
  for each row execute function set_ended_at();


-- ------------------------------------------------------------
-- 3. correct_option_id 必須屬於同一題的選項
-- ------------------------------------------------------------
create or replace function validate_correct_option()
returns trigger as $$
begin
  if not exists (
    select 1 from question_options
    where id = NEW.correct_option_id
      and question_id = NEW.question_id
  ) then
    raise exception 'correct_option_id 不屬於該題目的選項';
  end if;
  return NEW;
end;
$$ language plpgsql;

create trigger trg_validate_correct_option
  before insert or update on question_answers
  for each row execute function validate_correct_option();


-- ------------------------------------------------------------
-- 4. chosen_option_id 必須屬於同一題的選項
-- ------------------------------------------------------------
create or replace function validate_chosen_option()
returns trigger as $$
begin
  if not exists (
    select 1 from question_options
    where id = NEW.chosen_option_id
      and question_id = NEW.question_id
  ) then
    raise exception 'chosen_option_id 不屬於該題目的選項';
  end if;
  return NEW;
end;
$$ language plpgsql;

create trigger trg_validate_chosen_option
  before insert or update on answers
  for each row execute function validate_chosen_option();


-- ------------------------------------------------------------
-- 5. 同時房間數限制
-- ------------------------------------------------------------
create or replace function check_max_active_rooms()
returns trigger as $$
declare
  active_count  integer;
  max_rooms     integer;
begin
  if NEW.status = 'playing' and (OLD.status is null or OLD.status <> 'playing') then
    select count(*) into active_count
    from rooms
    where host_id = NEW.host_id
      and status = 'playing'
      and id <> NEW.id;

    select max_active_rooms into max_rooms
    from host_accounts
    where id = NEW.host_id;

    if active_count >= max_rooms then
      raise exception '已達同時進行中房間數上限（%個），請結束現有房間後再試。', max_rooms;
    end if;
  end if;
  return NEW;
end;
$$ language plpgsql security definer
   set search_path = public;

create trigger trg_check_max_active_rooms
  before update on rooms
  for each row execute function check_max_active_rooms();


-- ------------------------------------------------------------
-- 6. 自動計分（show_answer 變 true 時觸發）
--    規則：答對 1000 分 + 速度加分最高 500 分
--    逾時作答強制 0 分，所有時間以 UTC 計算
-- ------------------------------------------------------------
create or replace function calculate_scores_on_reveal()
returns trigger as $$
declare
  q_id          uuid;
  q_started_at  timestamptz;
  q_time_limit  integer;
  correct_opt   uuid;
begin
  if NEW.show_answer = true and OLD.show_answer = false then

    q_id         := NEW.current_question_id;
    q_started_at := NEW.question_started_at;

    select time_limit into q_time_limit
    from questions where id = q_id;

    select correct_option_id into correct_opt
    from question_answers where question_id = q_id;

    -- 判斷對錯，逾時強制錯誤
    update answers
    set is_correct = (
      chosen_option_id = correct_opt
      and answered_at <= q_started_at + (q_time_limit || ' seconds')::interval
    )
    where question_id = q_id;

    -- 計算並累加分數
    update players p
    set score = score + (
      select case
        when a.is_correct then
          1000 + greatest(0,
            floor(
              (1 - extract(epoch from (a.answered_at - q_started_at)) / q_time_limit)
              * 500
            )::integer
          )
        else 0
      end
      from answers a
      where a.player_id = p.id
        and a.question_id = q_id
    )
    where p.room_id = NEW.id
      and exists (
        select 1 from answers a
        where a.player_id = p.id and a.question_id = q_id
      );

  end if;
  return NEW;
end;
$$ language plpgsql security definer
   set search_path = public;

create trigger trg_calculate_scores
  after update on rooms
  for each row execute function calculate_scores_on_reveal();


-- ------------------------------------------------------------
-- 7. 題庫鎖定：status = playing 或 ended 時禁止修改/刪除題目
-- ------------------------------------------------------------
create or replace function lock_questions_when_playing()
returns trigger as $$
declare
  r_status room_status;
begin
  select status into r_status from rooms where id = OLD.room_id;
  if r_status in ('playing', 'ended') then
    raise exception '遊戲進行中或已結束，無法修改或刪除題目';
  end if;
  return OLD;
end;
$$ language plpgsql set search_path = public;

create trigger trg_lock_questions_when_playing
  before update or delete on questions
  for each row execute function lock_questions_when_playing();


-- ------------------------------------------------------------
-- 8. 選項鎖定：同上，連帶保護 question_options
-- ------------------------------------------------------------
create or replace function lock_options_when_playing()
returns trigger as $$
declare
  r_status room_status;
begin
  select r.status into r_status
  from rooms r
  join questions q on q.room_id = r.id
  where q.id = OLD.question_id;

  if r_status in ('playing', 'ended') then
    raise exception '遊戲進行中或已結束，無法修改或刪除選項';
  end if;
  return OLD;
end;
$$ language plpgsql set search_path = public;

create trigger trg_lock_options_when_playing
  before update or delete on question_options
  for each row execute function lock_options_when_playing();


-- ------------------------------------------------------------
-- 9. current_question_id 變更時自動寫入 question_started_at = now()
--    由 DB 端寫入，確保所有 client 使用同一 UTC 時間戳，
--    避免主持人裝置時鐘偏移影響倒數計時。
-- ------------------------------------------------------------
create or replace function set_question_started_at()
returns trigger as $$
begin
  if NEW.current_question_id is distinct from OLD.current_question_id
     and NEW.current_question_id is not null then
    NEW.question_started_at := now();
  end if;
  return NEW;
end;
$$ language plpgsql set search_path = public;

create trigger trg_set_question_started_at
  before update on rooms
  for each row execute function set_question_started_at();


-- ------------------------------------------------------------
-- 10. 同步 total_questions：題目新增/刪除時自動維護計數
--    waiting 狀態下即時準確，玩家等待室可直接顯示正確題數
--    （題庫鎖定 Trigger 7 已確保 playing/ended 後無法刪題，
--      所以 total_questions 在遊戲開始後不會再變動）
-- ------------------------------------------------------------
create or replace function sync_total_questions()
returns trigger as $$
begin
  if TG_OP = 'INSERT' then
    update rooms set total_questions = total_questions + 1
    where id = NEW.room_id;
    return NEW;
  elsif TG_OP = 'DELETE' then
    update rooms set total_questions = total_questions - 1
    where id = OLD.room_id;
    return OLD;
  end if;
  return null;
end;
$$ language plpgsql set search_path = public;

create trigger trg_sync_total_questions
  after insert or delete on questions
  for each row execute function sync_total_questions();


-- ------------------------------------------------------------
-- 11. 玩家換答案（UPSERT）需要 UPDATE RLS policy
--     INSERT policy 只涵蓋首次寫入；
--     ON CONFLICT DO UPDATE 走的是 UPDATE path，需要獨立 policy。
-- ------------------------------------------------------------


-- ============================================================
-- pg_cron 排程
-- ============================================================

-- 每日 00:00 UTC 自動封鎖：已過期 或 尚未到授權開始日 的主持人帳號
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

-- 每日 00:05 UTC 自動解封：授權期間已到達的主持人帳號
-- （valid_from 到達後自動恢復登入，無需人工操作）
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

-- 每週日 02:00 UTC 呼叫 Edge Function 清圖後再刪 DB
-- Edge Function (cleanup-old-rooms) 流程：
--   1. 查出 ended_at < now() - interval '30 days' 的 rooms
--   2. 逐一呼叫 Storage API 刪除 {host_id}/{room_id}/ 所有檔案
--   3. delete from rooms（cascade 自動清 questions/players/answers）
select cron.schedule(
  'cleanup-old-rooms',
  '0 2 * * 0',
  $$
    select net.http_post(
      url     := current_setting('app.supabase_functions_url') || '/cleanup-old-rooms',
      headers := jsonb_build_object(
        'Authorization', 'Bearer ' || current_setting('app.service_role_key'),
        'Content-Type',  'application/json'
      ),
      body    := '{}'::jsonb
    );
  $$
);


-- ============================================================
-- Supabase Storage（請在 Dashboard 或透過 Storage API 建立）
--
-- bucket name : quiz-media
-- public      : false（使用 RLS 控制存取）
--
-- Storage RLS 政策（Dashboard > Storage > Policies）：
--   INSERT / DELETE（Host）:
--     (storage.foldername(name))[1] = auth.uid()::text
--   SELECT（Public read）:
--     true
--
-- 圖片上傳限制（前端驗證 + Storage bucket 設定）：
--   最大單檔：5MB
--   支援格式：image/jpeg, image/png, image/webp
-- ============================================================


-- ============================================================
-- Super Admin 角色機制
-- ============================================================
--
-- Super Admin 帳號建立方式（在 Supabase Dashboard 手動執行一次）：
--
--   1. 在 Authentication > Users 建立 Super Admin 帳號
--   2. 執行以下 SQL 設定 role claim（改用 app_metadata，
--      只有 service_role key 可寫入，用戶無法自行竄改）：
--
--      update auth.users
--      set raw_app_meta_data = raw_app_meta_data || '{"role": "super_admin"}'
--      where email = 'your-super-admin@email.com';
--
-- 登入流程：
--   - Super Admin 與 Host 共用 /host/login 頁面
--   - 登入後前端讀取 session.user.app_metadata.role
--   - role = 'super_admin' → 導向 /super-admin
--   - 其他 → 導向 /host/dashboard
--
-- Super Admin 操作安全性：
--   - 所有需要 Admin API（ban/unban/createUser/list）的操作，
--     一律透過 Supabase Edge Function `admin-action` 執行
--   - Edge Function 收到請求後驗證 JWT 中的 app_metadata.role，
--     確認為 super_admin 才執行，否則回傳 403
--   - service_role key 僅存於 Edge Function 環境變數，
--     絕不暴露於前端
--
-- ⚠️  安全提醒：不可使用 user_metadata（raw_user_meta_data），
--     任何已登入用戶都可呼叫 supabase.auth.updateUser() 自行竄改，
--     必須使用 app_metadata（raw_app_meta_data）
-- ============================================================
