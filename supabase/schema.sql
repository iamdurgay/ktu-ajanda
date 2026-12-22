-- ============================================================================
-- KTÜ Ajanda - Supabase PostgreSQL Şeması + RLS + Depolama (Storage) Politikaları
-- Bu dosyayı Supabase Dashboard -> SQL Editor bölümüne yapıştırıp çalıştırın.
-- İdempotenttir: tekrar çalıştırıldığında hata vermez.
-- ============================================================================

create extension if not exists "pgcrypto";

-- ----------------------------------------------------------------------------
-- Yardımcı Tetikleyici Fonksiyonları
-- ----------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = timezone('utc', now());
  return new;
end;
$$;

-- ----------------------------------------------------------------------------
-- 1. PROFILES (Kullanıcı Profilleri)
-- ----------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  full_name text not null default '',
  department text not null default 'Bilgisayar Mühendisliği',
  catalog_url text not null default 'https://katalog.ktu.edu.tr/program/9?sekme=genel-bilgi',
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);

drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, full_name)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name', '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

alter table public.profiles enable row level security;

drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own"
  on public.profiles for select
  to authenticated
  using ((select auth.uid()) = id);

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own"
  on public.profiles for insert
  to authenticated
  with check ((select auth.uid()) = id);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

drop policy if exists "profiles_delete_own" on public.profiles;
create policy "profiles_delete_own"
  on public.profiles for delete
  to authenticated
  using ((select auth.uid()) = id);

-- ----------------------------------------------------------------------------
-- 2. SEMESTERS (Güz / Bahar / Yaz Dönemleri)
-- ----------------------------------------------------------------------------
create table if not exists public.semesters (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null,
  academic_year text not null default '2026-2027',
  term text not null check (term in ('guz', 'bahar', 'yaz')) default 'guz',
  start_date date not null,
  end_date date not null,
  is_active boolean not null default false,
  source_url text,
  created_at timestamptz not null default timezone('utc', now()),
  constraint chk_semester_dates check (end_date >= start_date)
);

create index if not exists idx_semesters_user on public.semesters(user_id);

alter table public.semesters enable row level security;

drop policy if exists "semesters_select_own" on public.semesters;
create policy "semesters_select_own"
  on public.semesters for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "semesters_insert_own" on public.semesters;
create policy "semesters_insert_own"
  on public.semesters for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "semesters_update_own" on public.semesters;
create policy "semesters_update_own"
  on public.semesters for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "semesters_delete_own" on public.semesters;
create policy "semesters_delete_own"
  on public.semesters for delete
  to authenticated
  using ((select auth.uid()) = user_id);

-- ----------------------------------------------------------------------------
-- 3. COURSES (Dersler)
-- ----------------------------------------------------------------------------
create table if not exists public.courses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  semester_id uuid not null references public.semesters(id) on delete cascade,
  code text not null default '',
  name text not null,
  instructor text not null default '',
  room text not null default '',
  credits integer not null default 3 check (credits >= 0 and credits <= 30),
  weekly_hours integer not null default 3 check (weekly_hours >= 1 and weekly_hours <= 40),
  max_absence_hours integer not null default 12 check (max_absence_hours >= 0 and max_absence_hours <= 200),
  grade_level integer check (grade_level is null or (grade_level between 1 and 4)),
  color_hex text not null default '#00406C',
  created_at timestamptz not null default timezone('utc', now())
);

create index if not exists idx_courses_user on public.courses(user_id);
create index if not exists idx_courses_semester on public.courses(semester_id);

alter table public.courses enable row level security;

drop policy if exists "courses_select_own" on public.courses;
create policy "courses_select_own"
  on public.courses for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "courses_insert_own" on public.courses;
create policy "courses_insert_own"
  on public.courses for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "courses_update_own" on public.courses;
create policy "courses_update_own"
  on public.courses for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "courses_delete_own" on public.courses;
create policy "courses_delete_own"
  on public.courses for delete
  to authenticated
  using ((select auth.uid()) = user_id);

-- ----------------------------------------------------------------------------
-- 4. COURSE_SCHEDULES (Haftalık Ders Programı Saatleri)
-- ----------------------------------------------------------------------------
create table if not exists public.course_schedules (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  day_of_week integer not null check (day_of_week between 1 and 7),
  start_time text not null,
  end_time text not null,
  room text not null default '',
  created_at timestamptz not null default timezone('utc', now())
);

create index if not exists idx_schedules_user on public.course_schedules(user_id);
create index if not exists idx_schedules_course on public.course_schedules(course_id);

alter table public.course_schedules enable row level security;

drop policy if exists "schedules_select_own" on public.course_schedules;
create policy "schedules_select_own"
  on public.course_schedules for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "schedules_insert_own" on public.course_schedules;
create policy "schedules_insert_own"
  on public.course_schedules for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "schedules_update_own" on public.course_schedules;
create policy "schedules_update_own"
  on public.course_schedules for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "schedules_delete_own" on public.course_schedules;
create policy "schedules_delete_own"
  on public.course_schedules for delete
  to authenticated
  using ((select auth.uid()) = user_id);

-- ----------------------------------------------------------------------------
-- 5. EXAMS (Vize, Final, Bütünleme, Quiz, Ödev)
-- ----------------------------------------------------------------------------
create table if not exists public.exams (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  exam_type text not null check (exam_type in ('vize', 'final', 'butunleme', 'quiz', 'odev')) default 'vize',
  title text not null,
  exam_date timestamptz not null,
  location text not null default '',
  weight integer check (weight is null or (weight >= 0 and weight <= 100)),
  score numeric(5,2) check (score is null or (score >= 0 and score <= 100)),
  notes text not null default '',
  reminder_days integer[] not null default array[7, 3, 1, 0],
  created_at timestamptz not null default timezone('utc', now())
);

create index if not exists idx_exams_user on public.exams(user_id);
create index if not exists idx_exams_course on public.exams(course_id);
create index if not exists idx_exams_date on public.exams(exam_date);

alter table public.exams enable row level security;

drop policy if exists "exams_select_own" on public.exams;
create policy "exams_select_own"
  on public.exams for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "exams_insert_own" on public.exams;
create policy "exams_insert_own"
  on public.exams for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "exams_update_own" on public.exams;
create policy "exams_update_own"
  on public.exams for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "exams_delete_own" on public.exams;
create policy "exams_delete_own"
  on public.exams for delete
  to authenticated
  using ((select auth.uid()) = user_id);

-- ----------------------------------------------------------------------------
-- 6. ATTENDANCE_LOGS (Devamsızlık Kayıtları)
-- ----------------------------------------------------------------------------
create table if not exists public.attendance_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  log_date date not null,
  hours integer not null default 1 check (hours >= 1 and hours <= 24),
  reason text not null default '',
  created_at timestamptz not null default timezone('utc', now())
);

create index if not exists idx_attendance_user on public.attendance_logs(user_id);
create index if not exists idx_attendance_course on public.attendance_logs(course_id);

alter table public.attendance_logs enable row level security;

drop policy if exists "attendance_select_own" on public.attendance_logs;
create policy "attendance_select_own"
  on public.attendance_logs for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "attendance_insert_own" on public.attendance_logs;
create policy "attendance_insert_own"
  on public.attendance_logs for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "attendance_update_own" on public.attendance_logs;
create policy "attendance_update_own"
  on public.attendance_logs for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "attendance_delete_own" on public.attendance_logs;
create policy "attendance_delete_own"
  on public.attendance_logs for delete
  to authenticated
  using ((select auth.uid()) = user_id);

-- ----------------------------------------------------------------------------
-- 7. COURSE_NOTES (Ders Notları)
-- ----------------------------------------------------------------------------
create table if not exists public.course_notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  title text not null,
  content text not null default '',
  is_pinned boolean not null default false,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);

create index if not exists idx_notes_user on public.course_notes(user_id);
create index if not exists idx_notes_course on public.course_notes(course_id);

drop trigger if exists trg_course_notes_updated_at on public.course_notes;
create trigger trg_course_notes_updated_at
  before update on public.course_notes
  for each row execute function public.set_updated_at();

alter table public.course_notes enable row level security;

drop policy if exists "notes_select_own" on public.course_notes;
create policy "notes_select_own"
  on public.course_notes for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "notes_insert_own" on public.course_notes;
create policy "notes_insert_own"
  on public.course_notes for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "notes_update_own" on public.course_notes;
create policy "notes_update_own"
  on public.course_notes for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "notes_delete_own" on public.course_notes;
create policy "notes_delete_own"
  on public.course_notes for delete
  to authenticated
  using ((select auth.uid()) = user_id);

-- ----------------------------------------------------------------------------
-- 8. NOTE_ATTACHMENTS (PDF ve Fotoğraf Ekleri)
-- ----------------------------------------------------------------------------
create table if not exists public.note_attachments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  note_id uuid not null references public.course_notes(id) on delete cascade,
  file_name text not null,
  file_type text not null check (file_type in ('pdf', 'image')) default 'pdf',
  mime_type text not null default 'application/pdf',
  file_size bigint not null default 0,
  storage_path text not null,
  created_at timestamptz not null default timezone('utc', now())
);

create index if not exists idx_attachments_user on public.note_attachments(user_id);
create index if not exists idx_attachments_note on public.note_attachments(note_id);

alter table public.note_attachments enable row level security;

drop policy if exists "attachments_select_own" on public.note_attachments;
create policy "attachments_select_own"
  on public.note_attachments for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "attachments_insert_own" on public.note_attachments;
create policy "attachments_insert_own"
  on public.note_attachments for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "attachments_update_own" on public.note_attachments;
create policy "attachments_update_own"
  on public.note_attachments for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "attachments_delete_own" on public.note_attachments;
create policy "attachments_delete_own"
  on public.note_attachments for delete
  to authenticated
  using ((select auth.uid()) = user_id);

-- ----------------------------------------------------------------------------
-- 9. DATA API ERİŞİM YETKİLERİ (authenticated rolü için açık GRANT)
-- ----------------------------------------------------------------------------
grant select, insert, update, delete on
  public.profiles,
  public.semesters,
  public.courses,
  public.course_schedules,
  public.exams,
  public.attendance_logs,
  public.course_notes,
  public.note_attachments
to authenticated;

-- ----------------------------------------------------------------------------
-- 10. STORAGE BUCKET VE RLS POLİTİKALARI (note-attachments)
-- ----------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('note-attachments', 'note-attachments', false)
on conflict (id) do nothing;

drop policy if exists "note_attachments_storage_select" on storage.objects;
create policy "note_attachments_storage_select"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'note-attachments'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "note_attachments_storage_insert" on storage.objects;
create policy "note_attachments_storage_insert"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'note-attachments'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "note_attachments_storage_update" on storage.objects;
create policy "note_attachments_storage_update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'note-attachments'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'note-attachments'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "note_attachments_storage_delete" on storage.objects;
create policy "note_attachments_storage_delete"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'note-attachments'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- ----------------------------------------------------------------------------
-- 11. HESAP SİLME FONKSİYONU (delete_my_account)
-- Kullanıcı yalnızca kendi hesabını kalıcı olarak silebilir (ON DELETE CASCADE).
-- ----------------------------------------------------------------------------
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Oturum açık değil.';
  end if;

  delete from auth.users where id = v_uid;
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
