-- 민정 팀케어카드 한도체크 · Supabase 스키마
-- Supabase 대시보드 → SQL Editor 에 통째로 붙여넣고 Run.
-- 여러 번 실행해도 안전합니다. 조직 · 카드 기본값은 조직이 하나도 없을 때만 들어갑니다.

-- 이전 버전(부서 1단계 구조) 표가 있으면 정리. 승인내역(transactions)은 그대로 둡니다.
do $$
begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'budgets' and column_name = 'scope') then
    drop table if exists adjustments, budgets, cards, departments, settings cascade;
  end if;
end $$;

-- 조직: 본부 → 사업부 → 팀. '직속'은 본부·사업부 직속 인원에게 따로 주는 한도 묶음
create table if not exists units (
  id         uuid primary key default gen_random_uuid(),
  parent_id  uuid references units(id) on delete cascade,
  name       text not null,
  leader     text not null default '',
  kind       text not null default '팀' check (kind in ('본부', '사업부', '팀', '직속')),
  note       text not null default '',
  sort       int  not null default 0,
  created_at timestamptz not null default now()
);

-- 카드 끝 4자리 → 사용자 · 조직
create table if not exists cards (
  last4   text primary key check (last4 ~ '^\d{4}$'),
  holder  text not null default '',
  company text not null default '',            -- 카드사 엑셀이 나오는 법인 (우신 / 웨이브넷)
  unit_id uuid references units(id) on delete set null
);

-- 월별 한도 = 인원 × 1인 금액, 일괄 금액이 있으면 일괄 금액
-- 해당 월에 값이 없으면 앱이 가장 최근 이전 달 값을 이어서 씁니다.
create table if not exists budgets (
  month      text   not null check (month ~ '^\d{4}-\d{2}$'),
  unit_id    uuid   not null references units(id) on delete cascade,
  headcount  int    not null default 0 check (headcount >= 0),
  per_person bigint not null default 0 check (per_person >= 0),
  lump       bigint not null default 0 check (lump >= 0),
  primary key (month, unit_id)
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
  id         uuid primary key default gen_random_uuid(),
  month      text   not null,
  unit_id    uuid   references units(id) on delete set null,
  memo       text   not null default '',
  amount     bigint not null check (amount > 0),
  created_at timestamptz not null default now()
);
create index if not exists adjustments_month_idx on adjustments (month);

-- 로그인 없이 쓰는 앱: 주소(anon 키)를 가진 사람은 누구나 읽고 쓸 수 있음
do $$
declare t text;
begin
  foreach t in array array['units', 'cards', 'budgets', 'transactions', 'adjustments'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists "app access" on %I', t);
    execute format('create policy "app access" on %I for all to anon, authenticated using (true) with check (true)', t);
  end loop;
end $$;

-- 기본 조직도 · 카드 · 이번 달 1인 금액 (조직이 비어 있을 때만). 인원은 앱의 한도 설정에서 입력하세요.
do $$
declare
  m text := to_char(now() at time zone 'Asia/Seoul', 'YYYY-MM');
  hq uuid; hq_direct uuid; mkt uuid; t_mkt uuid; t_sh uuid; t_ca uuid; t_ca2 uuid; t_sup uuid;
  dist uuid; dist_direct uuid; t_dist1 uuid; mob uuid; ws uuid; t_ws1 uuid; t_ws2 uuid; wsg uuid; t_wsg1 uuid;
begin
  if exists (select 1 from units) then return; end if;

  insert into units (name, leader, kind, sort, note) values ('사업운영본부', '서선홍', '본부', 1, '본부 직속: 서선홍 · 김해성 · 김민정 · 김한아 · 엄태공 · 손유빈') returning id into hq;
  insert into units (parent_id, name, leader, kind, sort, note) values (hq, '본부 직속 · 김한아', '김한아', '직속', 1, '김한아 · 엄태공 · 손유빈 일괄') returning id into hq_direct;

  insert into units (parent_id, name, kind, sort) values (hq, '영업마케팅부', '사업부', 2) returning id into mkt;
  insert into units (parent_id, name, leader, kind, sort) values (mkt, '마케팅팀', '이동휘', '팀', 1) returning id into t_mkt;
  insert into units (parent_id, name, leader, kind, sort) values (mkt, '시흥영업팀', '최시형', '팀', 2) returning id into t_sh;
  insert into units (parent_id, name, leader, kind, sort) values (mkt, '천안영업팀', '조광연', '팀', 3) returning id into t_ca;
  insert into units (parent_id, name, leader, kind, sort) values (t_ca, '천안청약팀', '조광연', '팀', 1) returning id into t_ca2;
  insert into units (parent_id, name, leader, kind, sort) values (mkt, '영업지원팀', '이지은', '팀', 4) returning id into t_sup;

  insert into units (parent_id, name, kind, sort, note) values (hq, '유통사업부', '사업부', 3, '사업부 직속: 김담민 · 박재현 · 양승하') returning id into dist;
  insert into units (parent_id, name, leader, kind, sort) values (dist, '유통사업부 직속 · 김담민', '김담민', '직속', 1) returning id into dist_direct;
  insert into units (parent_id, name, leader, kind, sort) values (dist, '유통1팀', '조은영', '팀', 2) returning id into t_dist1;

  insert into units (parent_id, name, leader, kind, sort, note) values (hq, '모바일유통사업부', '김지훈', '사업부', 4, '김지훈 · 고지원') returning id into mob;

  insert into units (parent_id, name, kind, sort) values (hq, '우신영업사업부', '사업부', 5) returning id into ws;
  insert into units (parent_id, name, leader, kind, sort) values (ws, '우신1팀', '김석환', '팀', 1) returning id into t_ws1;
  insert into units (parent_id, name, leader, kind, sort) values (ws, '우신2팀', '김규림', '팀', 2) returning id into t_ws2;

  insert into units (parent_id, name, leader, kind, sort) values (hq, '우성영업사업부', '김지훈', '사업부', 6) returning id into wsg;
  insert into units (parent_id, name, leader, kind, sort) values (wsg, '우성1팀', '이상아', '팀', 1) returning id into t_wsg1;

  insert into cards (last4, holder, company, unit_id) values
    ('8341', '김민정', '우신', hq), ('5349', '김민정', '우신', hq), ('4368', '김민정', '', hq),
    ('2959', '김해성', '우신', hq), ('1111', '김한아 (임시 번호)', '', hq_direct),
    ('9640', '이동휘', '', t_mkt), ('7425', '최시형', '', t_sh), ('5536', '조광연', '', t_ca), ('2903', '이지은', '', t_sup),
    ('6116', '김담민', '웨이브넷', dist_direct), ('1645', '김규림', '', t_ws2), ('0273', '조은영', '웨이브넷', t_dist1),
    ('6717', '김지훈', '', mob), ('4305', '김석환', '', t_ws1),
    ('3427', '김지훈', '', wsg), ('0000', '이상아 (임시 번호)', '', t_wsg1)
  on conflict (last4) do nothing;

  -- 1인 금액: 본부 · 사업부 6만원, 팀 3만원. 직속 묶음은 일괄 20만원
  insert into budgets (month, unit_id, headcount, per_person, lump)
  select m, id,
         case when kind = '직속' and leader = '김한아' then 3 when kind = '직속' then 1 else 0 end,
         case kind when '팀' then 30000 when '직속' then 0 else 60000 end,
         case kind when '직속' then 200000 else 0 end
  from units
  on conflict (month, unit_id) do nothing;
end $$;
