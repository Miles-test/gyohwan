-- 권한 규칙 시험. Supabase SQL 편집기에서 실행한다.
-- 마지막에 일부러 오류를 내서 시험용 사용자와 데이터를 모두 되돌린다.
-- "모두 통과"가 오류 메시지로 나오면 정상이다.
do $$
declare
  a constant text := 'a0000000-0000-4000-8000-000000000001'; -- 제안자
  b constant text := 'a0000000-0000-4000-8000-000000000002'; -- 팀원
  c constant text := 'a0000000-0000-4000-8000-000000000003'; -- 팀원
  d constant text := 'a0000000-0000-4000-8000-000000000004'; -- 승인 대기
  proj constant text := '{"kind":"기타","title":"권한시험","sum":"요약","why":"이유","start":"2030-01-01","end":"2030-01-02","due":"2030-01-01","seats":[{"id":"","name":"T1","note":""},{"id":"","name":"T2","note":""}]}';
  t text[]; q text; got text; n int; fails text := ''; total int := 0;
begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data) values
    (a::uuid, 'authenticated', 'authenticated', 'perm-a@example.com', '{"name":"시험A"}'),
    (b::uuid, 'authenticated', 'authenticated', 'perm-b@example.com', '{"name":"시험B"}'),
    (c::uuid, 'authenticated', 'authenticated', 'perm-c@example.com', '{"name":"시험C"}'),
    (d::uuid, 'authenticated', 'authenticated', 'perm-d@example.com', '{"name":"시험D","role":"proposer","status":"active"}');
  update public.members set status = 'active' where id in (a::uuid, b::uuid, c::uuid);
  update public.members set role = 'proposer' where id = a::uuid;

  -- {설명, 사용자(빈 값이면 비로그인), SQL, 기대값: 영향받은 행 수 또는 오류 코드}
  foreach t slice 1 in array array[
    ['비로그인은 팀원을 못 본다', '', 'select 1 from public.members', '42501'],
    ['비로그인은 저장 함수를 못 쓴다', '', format('select public.save_project(%L)', proj), '42501'],
    ['가입 정보로 제안자가 될 수 없다', a, format('select 1 from public.members where id = %L and role = ''member'' and status = ''pending''', d), '1'],
    ['팀원은 저장 함수로 공고를 못 올린다', b, format('select public.save_project(%L)', proj), 'P0001'],
    ['팀원은 직접 공고를 못 넣는다', b, 'insert into public.projects (kind,title,summary,why,start_on,end_on,due_on) values (''기타'',''x'',''x'',''x'',''2030-01-01'',''2030-01-01'',''2030-01-01'')', '42501'],
    ['제안자는 공고를 올린다', a, format('select public.save_project(%L)', proj), '1'],
    ['팀원은 공고를 본다', b, 'select 1 from public.projects where title = ''권한시험''', '1'],
    ['승인 전에는 공고를 못 본다', d, 'select 1 from public.projects', '0'],
    ['승인 전에는 자기 정보만 본다', d, 'select 1 from public.members', '1'],
    ['팀원은 공고를 못 고친다', b, 'update public.projects set title = ''x'' where title = ''권한시험''', '0'],
    ['팀원은 스스로 확정 못 한다', b, format('update public.seats set filled_by = %L where id = ''{s1}''', b), '0'],
    ['팀원은 역할을 못 바꾼다', b, format('update public.members set role = ''proposer'' where id = %L', b), '42501'],
    ['팀원은 자기 이름을 고친다', b, format('update public.members set job = ''시험'' where id = %L', b), '1'],
    ['팀원은 남의 이름을 못 고친다', b, format('update public.members set name = ''x'' where id = %L', c), '0'],
    ['남의 이름으로 손들 수 없다', b, format('insert into public.hands (seat_id, member_id) values (''{s1}'', %L)', c), '42501'],
    ['승인 전에는 손들 수 없다', d, format('insert into public.hands (seat_id, member_id) values (''{s1}'', %L)', d), '42501'],
    ['팀원은 손든다', b, format('insert into public.hands (seat_id, member_id) values (''{s1}'', %L)', b), '1'],
    ['한마디는 500자를 넘을 수 없다', b, format('insert into public.hands (seat_id, member_id, msg) values (''{s2}'', %L, repeat(''가'', 501))', b), '23514'],
    ['한마디는 500자까지 쓴다', b, format('insert into public.hands (seat_id, member_id, msg) values (''{s2}'', %L, repeat(''가'', 500))', b), '1'],
    ['남의 손을 못 내린다', c, 'delete from public.hands where seat_id = ''{s1}''', '0'],
    ['부탁받지 않으면 수락 못 한다', c, 'select public.answer_ask(''{s1}'', true)', 'P0001'],
    ['팀원은 가입을 승인 못 한다', c, format('select public.review_member(%L, true)', d), 'P0001'],
    ['제안자는 부탁한다', a, format('update public.seats set asked = %L where id = ''{s1}''', c), '1'],
    ['부탁받은 사람은 수락한다', c, 'select public.answer_ask(''{s1}'', true)', '1'],
    ['수락하면 확정된다', b, format('select 1 from public.seats where id = ''{s1}'' and filled_by = %L and asked is null', c), '1'],
    ['이미 맡은 사람은 또 손들 수 없다', c, format('insert into public.hands (seat_id, member_id) values (''{s2}'', %L)', c), '42501'],
    ['제안자는 확정한다', a, format('update public.seats set filled_by = %L where id = ''{s2}''', b), '1'],
    ['확정된 사람의 손들기는 정리된다', a, format('select 1 from public.hands where member_id = %L', b), '0'],
    ['제안자는 가입을 승인한다', a, format('select public.review_member(%L, true)', d), '1'],
    ['승인되면 공고를 본다', d, 'select 1 from public.projects where title = ''권한시험''', '1'],
    ['팀원은 공고를 못 지운다', b, 'delete from public.projects where title = ''권한시험''', '0'],
    ['제안자는 공고를 지운다', a, 'delete from public.projects where title = ''권한시험''', '1']
  ] loop
    q := t[3];
    if q like '%{s%' then
      select replace(replace(q, '{s1}', min(s.id::text) filter (where s.name = 'T1')), '{s2}', min(s.id::text) filter (where s.name = 'T2'))
        into q from public.seats s join public.projects p on p.id = s.project_id where p.title = '권한시험';
    end if;
    perform set_config('request.jwt.claims', case when t[2] = '' then '' else json_build_object('sub', t[2], 'role', 'authenticated')::text end, true);
    perform set_config('role', case when t[2] = '' then 'anon' else 'authenticated' end, true);
    begin
      execute q;
      get diagnostics n = row_count;
      got := n::text;
    exception when others then got := sqlstate;
    end;
    perform set_config('role', 'postgres', true);
    total := total + 1;
    if got is distinct from t[4] then fails := fails || format(E'\n- %s: 기대 %s, 실제 %s', t[1], t[4], got); end if;
  end loop;
  raise exception '%', case when fails = '' then format('모두 통과: %s개 (시험 데이터는 되돌렸습니다)', total) else '실패:' || fails end;
end $$;
