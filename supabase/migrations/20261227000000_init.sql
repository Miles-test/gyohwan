-- 교환국: 팀원, 프로젝트, 포지션, 손들기
-- 화면에서 버튼을 숨기는 것과 별개로, 권한은 모두 여기서 지킨다.

create schema if not exists private;
grant usage on schema private to authenticated;

create table public.members (
  id uuid primary key references auth.users on delete cascade,
  name text not null check (char_length(name) between 1 and 30),
  job text not null default '' check (char_length(job) <= 40),
  role text not null default 'member' check (role in ('proposer', 'member')),
  status text not null default 'pending' check (status in ('pending', 'active', 'blocked')),
  created_at timestamptz not null default now()
);

create table public.projects (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid default auth.uid() references public.members on delete set null,
  kind text not null check (char_length(kind) <= 20),
  title text not null check (char_length(title) between 1 and 60),
  summary text not null check (char_length(summary) between 1 and 100),
  why text not null check (char_length(why) between 1 and 5000),
  work text not null default '' check (char_length(work) <= 5000),
  output text not null default '' check (char_length(output) <= 500),
  way text not null default '' check (char_length(way) <= 200),
  start_on date not null,
  end_on date not null,
  due_on date not null,
  status text not null default 'open' check (status in ('open', 'run', 'done')),
  created_at timestamptz not null default now(),
  check (end_on >= start_on)
);

create table public.seats (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  note text not null default '' check (char_length(note) <= 200),
  sort int not null default 0,
  filled_by uuid references public.members on delete set null,
  asked uuid references public.members on delete set null
);
create index on public.seats (project_id);
create index on public.seats (asked);
-- 한 프로젝트에서 한 사람은 한 자리만 맡는다.
create unique index on public.seats (project_id, filled_by) where filled_by is not null;

create table public.hands (
  seat_id uuid not null references public.seats on delete cascade,
  member_id uuid not null references public.members on delete cascade,
  msg text not null default '' check (char_length(msg) <= 80),
  created_at timestamptz not null default now(),
  primary key (seat_id, member_id)
);
create index on public.hands (member_id);

create function private.is_active() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.members where id = auth.uid() and status = 'active');
$$;

create function private.is_proposer() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.members where id = auth.uid() and status = 'active' and role = 'proposer');
$$;

create function private.can_raise(p_seat uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.seats s join public.projects p on p.id = s.project_id
    where s.id = p_seat and s.filled_by is null and p.status = 'open'
      and not exists (select 1 from public.seats x where x.project_id = p.id and x.filled_by = auth.uid())
  );
$$;

-- 가입하면 승인 대기 상태로 등록한다. 역할은 가입 정보로 정할 수 없다.
create function private.on_signup() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.members (id, name, job) values (
    new.id,
    left(coalesce(nullif(trim(new.raw_user_meta_data ->> 'name'), ''), '이름 없음'), 30),
    left(coalesce(trim(new.raw_user_meta_data ->> 'job'), ''), 40)
  );
  return new;
end $$;
create trigger on_signup after insert on auth.users for each row execute function private.on_signup();

-- 자리가 확정되면 같은 프로젝트에 남은 그 사람의 손들기와 요청을 정리한다.
create function private.on_filled() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.hands h using public.seats s
    where h.seat_id = s.id and s.project_id = new.project_id and h.member_id = new.filled_by;
  update public.seats set asked = null
    where project_id = new.project_id and asked is not null and (asked = new.filled_by or id = new.id);
  return null;
end $$;
create trigger on_filled after update of filled_by on public.seats for each row
  when (new.filled_by is not null and new.filled_by is distinct from old.filled_by)
  execute function private.on_filled();

alter table public.members enable row level security;
alter table public.projects enable row level security;
alter table public.seats enable row level security;
alter table public.hands enable row level security;

revoke all on public.members, public.projects, public.seats, public.hands from anon, authenticated;
grant select on public.members, public.projects, public.seats, public.hands to authenticated;
grant update (name, job) on public.members to authenticated;
grant insert, update, delete on public.projects, public.seats to authenticated;
grant insert (seat_id, member_id, msg), delete on public.hands to authenticated;

create policy "팀원 보기" on public.members for select to authenticated
  using (id = (select auth.uid()) or (select private.is_active()));
create policy "내 정보 고치기" on public.members for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "프로젝트 보기" on public.projects for select to authenticated using ((select private.is_active()));
create policy "제안자만 올리기" on public.projects for insert to authenticated
  with check ((select private.is_proposer()) and owner_id = (select auth.uid()));
create policy "제안자만 고치기" on public.projects for update to authenticated
  using ((select private.is_proposer())) with check ((select private.is_proposer()));
create policy "제안자만 삭제" on public.projects for delete to authenticated using ((select private.is_proposer()));

create policy "포지션 보기" on public.seats for select to authenticated using ((select private.is_active()));
create policy "제안자만 포지션 추가" on public.seats for insert to authenticated with check ((select private.is_proposer()));
create policy "제안자만 포지션 고치기" on public.seats for update to authenticated
  using ((select private.is_proposer())) with check ((select private.is_proposer()));
create policy "제안자만 포지션 삭제" on public.seats for delete to authenticated using ((select private.is_proposer()));

create policy "손든 사람 보기" on public.hands for select to authenticated using ((select private.is_active()));
create policy "팀원이 손들기" on public.hands for insert to authenticated
  with check (member_id = (select auth.uid()) and (select private.is_active())
    and not (select private.is_proposer()) and private.can_raise(seat_id));
create policy "내 손 내리기" on public.hands for delete to authenticated using (member_id = (select auth.uid()));

-- 부탁받은 사람만 답할 수 있다.
create function public.answer_ask(p_seat uuid, p_yes boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_active() then raise exception '권한이 없습니다.'; end if;
  update public.seats s
    set filled_by = case when p_yes then auth.uid() end, asked = null
    from public.projects p
    where s.id = p_seat and p.id = s.project_id and p.status = 'open'
      and s.asked = auth.uid() and s.filled_by is null;
  if not found then raise exception '이미 처리되었거나 취소된 요청입니다.'; end if;
end $$;

create function public.review_member(p_member uuid, p_ok boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_proposer() then raise exception '제안자만 할 수 있습니다.'; end if;
  update public.members set status = case when p_ok then 'active' else 'blocked' end
    where id = p_member and status = 'pending';
end $$;

-- 프로젝트와 포지션을 한 번에 저장한다. 호출한 사람의 권한으로 실행된다.
create function public.save_project(p jsonb) returns uuid
language plpgsql security invoker set search_path = '' as $$
declare
  v_id uuid := nullif(p ->> 'id', '')::uuid;
  v_seats jsonb := p -> 'seats';
begin
  if not private.is_proposer() then raise exception '제안자만 할 수 있습니다.'; end if;
  if coalesce(jsonb_array_length(v_seats), 0) not between 1 and 30 then
    raise exception '포지션은 1개에서 30개까지 넣을 수 있습니다.';
  end if;
  if v_id is null then
    insert into public.projects (kind, title, summary, why, work, output, way, start_on, end_on, due_on)
    values (p ->> 'kind', trim(p ->> 'title'), trim(p ->> 'sum'), trim(p ->> 'why'), coalesce(p ->> 'work', ''),
      coalesce(p ->> 'out', ''), coalesce(p ->> 'way', ''), (p ->> 'start')::date, (p ->> 'end')::date, (p ->> 'due')::date)
    returning id into v_id;
  else
    update public.projects set kind = p ->> 'kind', title = trim(p ->> 'title'), summary = trim(p ->> 'sum'),
      why = trim(p ->> 'why'), work = coalesce(p ->> 'work', ''), output = coalesce(p ->> 'out', ''),
      way = coalesce(p ->> 'way', ''), start_on = (p ->> 'start')::date, end_on = (p ->> 'end')::date, due_on = (p ->> 'due')::date
    where id = v_id;
    if not found then raise exception '프로젝트를 찾을 수 없습니다.'; end if;
  end if;
  delete from public.seats s where s.project_id = v_id and not exists (
    select 1 from jsonb_array_elements(v_seats) e where nullif(e ->> 'id', '')::uuid = s.id);
  update public.seats s set name = trim(e.v ->> 'name'), note = coalesce(e.v ->> 'note', ''), sort = e.n
    from jsonb_array_elements(v_seats) with ordinality e(v, n)
    where s.project_id = v_id and s.id = nullif(e.v ->> 'id', '')::uuid;
  insert into public.seats (project_id, name, note, sort)
    select v_id, trim(e.v ->> 'name'), coalesce(e.v ->> 'note', ''), e.n
    from jsonb_array_elements(v_seats) with ordinality e(v, n)
    where nullif(e.v ->> 'id', '') is null;
  return v_id;
end $$;

revoke execute on all functions in schema private from public, anon;
grant execute on function private.is_active(), private.is_proposer(), private.can_raise(uuid) to authenticated;
revoke execute on function public.answer_ask(uuid, boolean), public.review_member(uuid, boolean), public.save_project(jsonb) from public, anon;
grant execute on function public.answer_ask(uuid, boolean), public.review_member(uuid, boolean), public.save_project(jsonb) to authenticated;

alter publication supabase_realtime add table public.members, public.projects, public.seats, public.hands;
