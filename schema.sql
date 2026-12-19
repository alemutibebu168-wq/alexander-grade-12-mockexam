-- Alexander's Grade 12 Mock Exam database
create extension if not exists pgcrypto;

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists public.exams (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text default '',
  duration_minutes integer not null default 90 check(duration_minutes between 1 and 600),
  question_count integer not null default 50 check(question_count between 1 and 200),
  access_code text not null unique default upper(substr(encode(gen_random_bytes(6),'hex'),1,8)),
  published boolean not null default false,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);
create table if not exists public.questions (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null references public.exams(id) on delete cascade,
  order_number integer not null,
  question_text text not null,
  option_a text not null, option_b text not null, option_c text not null, option_d text not null,
  correct_answer text not null check(correct_answer in ('A','B','C','D')),
  explanation text default '',
  unique(exam_id,order_number)
);
create table if not exists public.submissions (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null references public.exams(id) on delete cascade,
  student_name text not null,
  score integer not null,
  correct_count integer not null,
  total_questions integer not null,
  percentage numeric(5,2) not null,
  created_at timestamptz not null default now()
);
create table if not exists public.submission_answers (
  id uuid primary key default gen_random_uuid(),
  submission_id uuid not null references public.submissions(id) on delete cascade,
  question_id uuid not null references public.questions(id) on delete cascade,
  student_answer text check(student_answer is null or student_answer in ('A','B','C','D')),
  is_correct boolean not null
);

alter table public.admin_users enable row level security;
alter table public.exams enable row level security;
alter table public.questions enable row level security;
alter table public.submissions enable row level security;
alter table public.submission_answers enable row level security;

create policy "admins read own admin row" on public.admin_users for select to authenticated using(user_id=auth.uid());
create policy "admins manage exams" on public.exams for all to authenticated using(exists(select 1 from public.admin_users a where a.user_id=auth.uid())) with check(exists(select 1 from public.admin_users a where a.user_id=auth.uid()));
create policy "admins manage questions" on public.questions for all to authenticated using(exists(select 1 from public.admin_users a where a.user_id=auth.uid())) with check(exists(select 1 from public.admin_users a where a.user_id=auth.uid()));
create policy "admins view submissions" on public.submissions for select to authenticated using(exists(select 1 from public.admin_users a where a.user_id=auth.uid()));
create policy "admins view answers" on public.submission_answers for select to authenticated using(exists(select 1 from public.admin_users a where a.user_id=auth.uid()));

-- Public exam retrieval deliberately omits the answer key and explanation.
create or replace function public.get_public_exam(p_code text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare e public.exams; q jsonb;
begin
 select * into e from public.exams where access_code=upper(p_code) and published=true;
 if not found then return null; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
   'id',id,'question_text',question_text,'option_a',option_a,'option_b',option_b,'option_c',option_c,'option_d',option_d
 ) order by order_number),'[]'::jsonb) into q from public.questions where exam_id=e.id;
 return jsonb_build_object('id',e.id,'title',e.title,'description',e.description,'duration_minutes',e.duration_minutes,'questions',q);
end $$;
grant execute on function public.get_public_exam(text) to anon, authenticated;

create or replace function public.submit_exam(p_code text,p_student_name text,p_answers jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare e public.exams; s uuid; total integer; correct integer; score_pct numeric; item jsonb; q public.questions; chosen text;
begin
 if length(trim(coalesce(p_student_name,'')))<2 or length(p_student_name)>100 then raise exception 'Enter a valid student name.'; end if;
 select * into e from public.exams where access_code=upper(p_code) and published=true;
 if not found then raise exception 'Exam not found or not published.'; end if;
 select count(*) into total from public.questions where exam_id=e.id;
 if total=0 then raise exception 'This exam has no questions.'; end if;
 correct:=0;
 for item in select * from jsonb_array_elements(coalesce(p_answers,'[]'::jsonb)) loop
   select * into q from public.questions where id=(item->>'question_id')::uuid and exam_id=e.id;
   if found then
     chosen:=upper(coalesce(item->>'answer',''));
     if chosen not in ('A','B','C','D') then chosen:=null; end if;
     if chosen=q.correct_answer then correct:=correct+1; end if;
   end if;
 end loop;
 score_pct:=round((correct::numeric/total)*100,2);
 insert into public.submissions(exam_id,student_name,score,correct_count,total_questions,percentage)
 values(e.id,trim(p_student_name),correct,correct,total,score_pct) returning id into s;
 for q in select * from public.questions where exam_id=e.id order by order_number loop
   chosen:=null;
   select upper(x->>'answer') into chosen from jsonb_array_elements(coalesce(p_answers,'[]'::jsonb)) x where x->>'question_id'=q.id::text limit 1;
   if chosen not in ('A','B','C','D') then chosen:=null; end if;
   insert into public.submission_answers(submission_id,question_id,student_answer,is_correct)
   values(s,q.id,chosen,chosen=q.correct_answer);
 end loop;
 return jsonb_build_object('submission_id',s);
end $$;
grant execute on function public.submit_exam(text,text,jsonb) to anon, authenticated;

create or replace function public.get_submission_result(p_submission_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare s public.submissions; r jsonb;
begin
 select * into s from public.submissions where id=p_submission_id;
 if not found then return null; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
  'question_text',q.question_text,'student_answer',a.student_answer,'correct_answer',q.correct_answer,'explanation',q.explanation,'is_correct',a.is_correct
 ) order by q.order_number),'[]'::jsonb) into r
 from public.submission_answers a join public.questions q on q.id=a.question_id where a.submission_id=s.id;
 return jsonb_build_object('student_name',s.student_name,'score',s.score,'correct_count',s.correct_count,'total_questions',s.total_questions,'percentage',s.percentage,'review',r);
end $$;
grant execute on function public.get_submission_result(uuid) to anon, authenticated;

-- IMPORTANT: After creating your first Auth user, replace the email below
-- and run this insert once to grant administrator access:
-- insert into public.admin_users(user_id)
-- select id from auth.users where email='YOUR_ADMIN_EMAIL@example.com';
