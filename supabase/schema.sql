-- 민정 팀케어카드 한도체크 · Supabase 스키마
-- Supabase 대시보드 → SQL Editor 에 통째로 붙여넣고 Run.
-- 여러 번 실행해도 안전합니다.

-- 본부 이름 같은 단일 설정값
create table if not exists settings (
  key   text primary key,
  value text not null default ''
);

-- 부서 (팀장 1명씩)
create table if not exists departments (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  manager    text not null default '',
  sort       int  not null default 0,
  created_at timestamptz not null default now()
);

-- 카드 끝 4자리 → 사용자 · 부서
create table if not exists cards (
  last4         text primary key check (last4 ~ '^\d{4}$'),
  holder        text not null default '',
  department_id uuid references departments(id) on delete set null
);

-- 월별 한도. scope = 'hq'(본부 통합 한도) 또는 부서 id
-- 해당 월에 값이 없으면 앱이 가장 최근 이전 달 값을 이어서 씁니다.
create table if not exists budgets (
  month  text   not null check (month ~ '^\d{4}-\d{2}$'),
  scope  text   not null,
  amount bigint not null check (amount >= 0),
  primary key (month, scope)
);

-- 카드사 엑셀에서 읽은 승인내역. id = 카드|승인번호|금액 (같은 건 중복 방지)
create table if not exists transactions (
  id          text primary key,
  month       text    not null,
  used_at     text    not null default '',     -- 'YYYY-MM-DD HH:MM'
  card_last4  text    not null,
  merchant    text    not null default '',
  amount      bigint  not null default 0,
  net         bigint  not null default 0,       -- 취소 반영 금액
  cancelled   boolean not null default false,
  status      text    not null default '',
  excluded    boolean not null default false,   -- 다른 한도로 쓴 건
  source_file text    not null default '',
  uploaded_at timestamptz not null default now()
);
create index if not exists transactions_month_idx on transactions (month);

-- 수기 차감(마이너스)
create table if not exists adjustments (
  id            uuid primary key default gen_random_uuid(),
  month         text   not null,
  department_id uuid   references departments(id) on delete cascade,
  memo          text   not null default '',
  amount        bigint not null check (amount > 0),
  created_at    timestamptz not null default now()
);
create index if not exists adjustments_month_idx on adjustments (month);

-- 로그인 없이 쓰는 앱: 주소(anon 키)를 가진 사람은 누구나 읽고 쓸 수 있음
do $$
declare t text;
begin
  foreach t in array array['settings','departments','cards','budgets','transactions','adjustments'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists "signed in users" on %I', t);
    execute format('drop policy if exists "app access" on %I', t);
    execute format('create policy "app access" on %I for all to anon, authenticated using (true) with check (true)', t);
  end loop;
end $$;

-- 처음 한 번 넣는 기본 데이터 (이미 있으면 건너뜀). 앱의 설정 화면에서 언제든 고칠 수 있습니다.
insert into settings (key, value) values ('hq_name', '본부') on conflict (key) do nothing;

do $$
declare d uuid;
begin
  if not exists (select 1 from departments) then
    insert into departments (name, manager, sort) values ('유통사업부', '', 1) returning id into d;
    insert into cards (last4, holder, department_id) values
      ('8341', '법인카드', d), ('5152', '법인카드', d),
      ('1645', '규림', d), ('6116', '담민', d), ('0273', '은영', d)
    on conflict (last4) do nothing;
  end if;
end $$;
