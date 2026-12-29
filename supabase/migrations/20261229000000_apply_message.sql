-- 지원 페이지에서 한마디를 500자까지 받는다.
alter table public.hands drop constraint hands_msg_check;
alter table public.hands add constraint hands_msg_check check (char_length(msg) <= 500);
