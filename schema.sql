-- לצידך · Supabase schema · closed pilot of up to 15 women plus Shani
-- Run once in Supabase Dashboard → SQL Editor → New query → Run.
-- Safe to run again: it creates what is missing and never deletes data.
-- After running, turn ON anonymous sign ins so women can enter by nickname:
--   Authentication → Sign In / Providers → Anonymous sign ins → ON
-- Leave "Allow new users to sign up" ON or anonymous entry will not work.
-- The app has no email sign up screen and join_pilot only accepts the
-- anonymous nickname entry, capped at 15 participants plus the admin.
-- Never paste the secret key into the app, GitHub or Vercel.

create extension if not exists pgcrypto;

-- ---------- tables ----------
create table if not exists public.profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  alias text not null check (char_length(alias) between 1 and 40),
  stage text not null,
  path text not null,
  community text not null,
  city text not null default '',
  bio text not null default '' check (char_length(bio) <= 240),
  color text not null default '#9D4E63',
  available_now boolean not null default false,
  is_demo boolean not null default false,
  is_admin boolean not null default false,
  removed boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.profiles add column if not exists removed boolean not null default false;

create table if not exists public.app_settings (
  id int primary key check (id = 1),
  joining_open boolean not null default true,
  capacity int not null default 15 check (capacity between 1 and 100)
);
insert into public.app_settings (id, joining_open, capacity) values (1, true, 15)
on conflict (id) do nothing;

create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  name text not null,
  description text not null default '',
  stage text not null default 'כללי',
  sort_order int not null default 0
);

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  hidden boolean not null default false,
  is_demo boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 600),
  created_at timestamptz not null default now()
);

create table if not exists public.post_hugs (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (post_id, profile_id)
);

create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('private', 'group')),
  title text not null default '',
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.conversation_members (
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  primary key (conversation_id, profile_id)
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now()
);

create table if not exists public.diary_entries (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles (id) on delete cascade,
  entry_date date not null,
  title text not null check (char_length(title) between 1 and 120),
  note text not null default '' check (char_length(note) <= 600),
  mood text not null default '',
  kind text not null default 'טיפול',
  created_at timestamptz not null default now()
);

create table if not exists public.food_entries (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles (id) on delete cascade,
  entry_date date not null,
  meal text not null check (char_length(meal) between 1 and 40),
  body text not null check (char_length(body) between 1 and 300),
  feeling text not null default '' check (char_length(feeling) <= 40),
  water integer not null default 0 check (water between 0 and 20),
  created_at timestamptz not null default now()
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts (id) on delete cascade,
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  reason text not null check (char_length(reason) between 1 and 200),
  status text not null default 'open' check (status in ('open', 'closed')),
  created_at timestamptz not null default now()
);

-- Short profile details each woman chooses to share. Empty or
-- "מעדיפה לא לומר" means hidden, and profile_public=false hides all
-- of them from the short profile card.
alter table public.profiles add column if not exists age_range text not null default '';
alter table public.profiles add column if not exists marital_status text not null default '';
alter table public.profiles add column if not exists looking_for text not null default '';
alter table public.profiles add column if not exists profile_public boolean not null default true;

-- Presence, like the green dot on Facebook. The app quietly stamps
-- last_seen_at while a woman has it open; she shows as connected for
-- about a minute and a half after her last stamp. Only the stamp is
-- shared with the other pilot members, never where she is in the app.
alter table public.profiles add column if not exists last_seen_at timestamptz;

-- In-app notifications. A comment, a hug on a post, or a private
-- or group message creates one for the women it concerns, so a popup
-- for everyone who already commented in the thread, so a popup jumps
-- for her inside the app. Only the recipient can read her own.
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  actor_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null default 'comment',
  post_id uuid references public.posts (id) on delete cascade,
  room_id uuid references public.rooms (id) on delete cascade,
  comment_id uuid references public.comments (id) on delete cascade,
  conversation_id uuid references public.conversations (id) on delete cascade,
  buddy_request_id uuid,
  body text not null default '' check (char_length(body) <= 200),
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists notifications_recipient_idx
  on public.notifications (recipient_id, created_at desc);
alter table public.notifications
  add column if not exists conversation_id uuid
  references public.conversations (id) on delete cascade;
alter table public.notifications
  add column if not exists buddy_request_id uuid;

create or replace function public.notify_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  target_post public.posts;
begin
  select * into target_post from public.posts where id = new.post_id;
  if target_post is null then
    return new;
  end if;
  insert into public.notifications
    (recipient_id, actor_id, kind, post_id, room_id, comment_id, body)
  select distinct recipient.id, new.author_id, 'comment',
         target_post.id, target_post.room_id, new.id, left(new.body, 200)
  from (
    select target_post.author_id as id
    union
    select c.author_id from public.comments c
    where c.post_id = new.post_id and c.id <> new.id
  ) targets
  join public.profiles recipient on recipient.id = targets.id
  where recipient.id <> new.author_id
    and not recipient.is_demo
    and not recipient.removed;
  return new;
end;
$$;
drop trigger if exists notify_comment on public.comments;
create trigger notify_comment
  after insert on public.comments
  for each row execute function public.notify_comment();

-- A hug on a post notifies the post author, like a comment does.
create or replace function public.notify_hug()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  target_post public.posts;
begin
  select * into target_post from public.posts where id = new.post_id;
  if target_post is null or target_post.author_id = new.profile_id then
    return new;
  end if;
  insert into public.notifications
    (recipient_id, actor_id, kind, post_id, room_id, body)
  select recipient.id, new.profile_id, 'hug',
         target_post.id, target_post.room_id, left(target_post.body, 200)
  from public.profiles recipient
  where recipient.id = target_post.author_id
    and not recipient.is_demo
    and not recipient.removed;
  return new;
end;
$$;
drop trigger if exists notify_hug on public.post_hugs;
create trigger notify_hug
  after insert on public.post_hugs
  for each row execute function public.notify_hug();

-- A private or group message notifies every other member of the
-- conversation, with a link back to that conversation.
create or replace function public.notify_message()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications
    (recipient_id, actor_id, kind, conversation_id, body)
  select recipient.id, new.sender_id, 'message',
         new.conversation_id, left(new.body, 200)
  from public.conversation_members member
  join public.profiles recipient on recipient.id = member.profile_id
  where member.conversation_id = new.conversation_id
    and recipient.id <> new.sender_id
    and not recipient.is_demo
    and not recipient.removed;
  return new;
end;
$$;
drop trigger if exists notify_message on public.messages;
create trigger notify_message
  after insert on public.messages
  for each row execute function public.notify_message();

create table if not exists public.buddy_requests (
  id uuid primary key default gen_random_uuid(),
  from_id uuid not null references public.profiles (id) on delete cascade,
  to_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'sent' check (status in ('sent', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  check (from_id <> to_id),
  unique (from_id, to_id)
);

create index if not exists posts_room_created_idx on public.posts (room_id, created_at desc);
create index if not exists comments_post_idx on public.comments (post_id, created_at);
create index if not exists messages_conv_idx on public.messages (conversation_id, created_at);
create index if not exists diary_profile_idx on public.diary_entries (profile_id, entry_date desc);
create index if not exists food_profile_idx on public.food_entries (profile_id, entry_date desc);
-- One real participant per nickname. Demo nicknames stay reusable so
-- Shani can enter as שני even though a demo שני exists.
create unique index if not exists profiles_real_alias_idx
  on public.profiles (lower(alias)) where not is_demo;

-- A journey buddy request notifies the woman who was chosen, and her
-- answer notifies the sender. She approves or declines in the app.
create or replace function public.notify_buddy_request()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications
    (recipient_id, actor_id, kind, buddy_request_id, body)
  select recipient.id, new.from_id, 'buddy', new.id,
         'מבקשת להיות חברה שלך למסע. אפשר לאשר או לדחות.'
  from public.profiles recipient
  where recipient.id = new.to_id
    and not recipient.is_demo
    and not recipient.removed;
  return new;
end;
$$;
drop trigger if exists notify_buddy_request on public.buddy_requests;
create trigger notify_buddy_request
  after insert on public.buddy_requests
  for each row execute function public.notify_buddy_request();

create or replace function public.notify_buddy_result()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = old.status or new.status not in ('accepted', 'declined') then
    return new;
  end if;
  update public.notifications set read_at = now()
  where recipient_id = new.to_id and buddy_request_id = new.id and read_at is null;
  insert into public.notifications
    (recipient_id, actor_id, kind, buddy_request_id, body)
  select recipient.id, new.to_id, 'buddy_result', new.id,
         case when new.status = 'accepted'
           then 'אישרה את בקשת החברה למסע. אפשר להתחיל לדבר.'
           else 'לא יכולה כרגע להיות חברה למסע. זה לא אישי.' end
  from public.profiles recipient
  where recipient.id = new.from_id
    and not recipient.is_demo
    and not recipient.removed;
  return new;
end;
$$;
drop trigger if exists notify_buddy_result on public.buddy_requests;
create trigger notify_buddy_result
  after update of status on public.buddy_requests
  for each row execute function public.notify_buddy_result();


-- ---------- helpers ----------
create or replace function public.my_profile_id()
returns uuid language sql stable security definer set search_path = public as $$
  select id from public.profiles where user_id = auth.uid() and not removed
$$;

create or replace function public.is_active_member()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.profiles
    where user_id = auth.uid() and not is_demo and not removed
  )
$$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((
    select is_admin and not removed from public.profiles where user_id = auth.uid()
  ), false)
$$;

create or replace function public.is_member(conv uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.conversation_members
    where conversation_id = conv and profile_id = public.my_profile_id()
  )
$$;

create or replace function public.guard_profile_privileges()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if new.is_admin is distinct from old.is_admin
       or new.is_demo is distinct from old.is_demo
       or new.removed is distinct from old.removed
       or new.user_id is distinct from old.user_id then
      raise exception 'only an admin can change is_admin, is_demo, removed or user_id';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists guard_profile_privileges on public.profiles;
create trigger guard_profile_privileges
  before update on public.profiles
  for each row execute function public.guard_profile_privileges();

-- ---------- pilot entry ----------
-- The welcome screen reads this before joining. Counts only, no names.
create or replace function public.pilot_status()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'joining_open', coalesce((select joining_open from public.app_settings where id = 1), false),
    'capacity', coalesce((select capacity from public.app_settings where id = 1), 15),
    'participant_count', (
      select count(*) from public.profiles
      where not is_demo and not is_admin and not removed
    ),
    'admin_joined', exists (
      select 1 from public.profiles where not is_demo and is_admin and not removed
    )
  )
$$;
revoke all on function public.pilot_status() from public;
grant execute on function public.pilot_status() to anon, authenticated;

-- Nickname entry for the closed pilot. Only the anonymous sign in from
-- the app link is accepted. The first real profile becomes the admin,
-- so Shani must open the Vercel link and join before sending it on.
create or replace function public.join_pilot(p_alias text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  existing public.profiles;
  settings public.app_settings;
  real_count int;
  participant_count int;
  new_profile public.profiles;
  group_id constant uuid := '50000000-0000-4000-8000-000000000001';
  colors text[] := array['#6D28B8', '#F26D8D', '#8B5CF6', '#F59E6C', '#EC4899', '#7C3AED'];
begin
  if uid is null then
    raise exception 'צריך להיכנס מהקישור של שני כדי להצטרף לפיילוט.';
  end if;
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) is not true then
    raise exception 'הכניסה לפיילוט היא בכינוי בלבד מתוך הקישור.';
  end if;
  perform pg_advisory_xact_lock(727272);

  select * into existing from public.profiles where user_id = uid;
  if found then
    if existing.removed then
      raise exception 'הגישה שלך לפיילוט הוסרה. דברי עם שני.';
    end if;
    insert into public.conversations (id, kind, title)
    values (group_id, 'group', 'צ׳אט המתנה לבטא')
    on conflict (id) do nothing;
    insert into public.conversation_members (conversation_id, profile_id)
    values (group_id, existing.id)
    on conflict do nothing;
    return to_jsonb(existing);
  end if;

  select * into settings from public.app_settings where id = 1;
  if settings is null or not settings.joining_open then
    raise exception 'ההצטרפות לפיילוט סגורה כרגע. דברי עם שני שהזמינה אותך.';
  end if;

  p_alias := trim(coalesce(p_alias, ''));
  if char_length(p_alias) < 2 or char_length(p_alias) > 40 then
    raise exception 'בחרי כינוי של שתי אותיות לפחות. אפשר כינוי מומצא.';
  end if;
  if exists (
    select 1 from public.profiles
    where not is_demo and lower(alias) = lower(p_alias)
  ) then
    raise exception 'הכינוי הזה כבר תפוס בפיילוט. בחרי כינוי אחר או הוסיפי מספר.';
  end if;

  select count(*) filter (where not removed),
         count(*) filter (where not removed and not is_admin)
    into real_count, participant_count
    from public.profiles where not is_demo;
  if real_count > 0 and participant_count >= settings.capacity then
    raise exception 'הפיילוט מלא כרגע. הוא מוגבל לחמש עשרה משתתפות. דברי עם שני.';
  end if;

  insert into public.profiles (
    user_id, name, alias, stage, path, community, city, bio,
    color, available_now, is_demo, is_admin, removed
  ) values (
    uid, p_alias, p_alias, 'תחילת הדרך', 'עוד בודקת', 'מעדיפה לא לומר', '', '',
    colors[1 + (participant_count % array_length(colors, 1))],
    false, false, real_count = 0, false
  )
  returning * into new_profile;

  insert into public.conversations (id, kind, title)
  values (group_id, 'group', 'צ׳אט המתנה לבטא')
  on conflict (id) do nothing;
  insert into public.conversation_members (conversation_id, profile_id)
  values (group_id, new_profile.id)
  on conflict do nothing;

  return to_jsonb(new_profile);
end;
$$;
revoke all on function public.join_pilot(text) from public;
grant execute on function public.join_pilot(text) to authenticated;

-- ---------- row level security ----------
-- A visitor with only the link sees demo content and the pilot count.
-- Real posts, chats, diary and reports open only to joined participants
-- who were not removed. Diary and private chats stay personal.
alter table public.profiles enable row level security;
alter table public.app_settings enable row level security;
alter table public.rooms enable row level security;
alter table public.posts enable row level security;
alter table public.comments enable row level security;
alter table public.post_hugs enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;
alter table public.diary_entries enable row level security;
alter table public.food_entries enable row level security;
alter table public.reports enable row level security;
alter table public.buddy_requests enable row level security;
alter table public.notifications enable row level security;

drop policy if exists "read demo or member profiles" on public.profiles;
create policy "read demo or member profiles" on public.profiles for select
  using (is_demo or user_id = auth.uid() or public.is_active_member());
drop policy if exists "create own profile" on public.profiles;
-- Profiles are created only through join_pilot, which enforces the cap.
drop policy if exists "update own profile" on public.profiles;
create policy "update own profile" on public.profiles for update to authenticated
  using (user_id = auth.uid() or public.is_admin())
  with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "read pilot settings" on public.app_settings;
create policy "read pilot settings" on public.app_settings for select using (true);
drop policy if exists "admin writes pilot settings" on public.app_settings;
create policy "admin writes pilot settings" on public.app_settings for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "read rooms" on public.rooms;
create policy "read rooms" on public.rooms for select using (true);
drop policy if exists "admin writes rooms" on public.rooms;
create policy "admin writes rooms" on public.rooms for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "read visible posts" on public.posts;
create policy "read visible posts" on public.posts for select
  using (
    (is_demo and not hidden)
    or (public.is_active_member() and (not hidden or public.is_admin()))
  );
drop policy if exists "create own post" on public.posts;
create policy "create own post" on public.posts for insert to authenticated
  with check (author_id = public.my_profile_id() and is_demo = false);
drop policy if exists "update own or admin post" on public.posts;
create policy "update own or admin post" on public.posts for update to authenticated
  using (author_id = public.my_profile_id() or public.is_admin())
  with check (author_id = public.my_profile_id() or public.is_admin());
drop policy if exists "delete own or admin post" on public.posts;
create policy "delete own or admin post" on public.posts for delete to authenticated
  using (author_id = public.my_profile_id() or public.is_admin());

drop policy if exists "read comments of visible posts" on public.comments;
create policy "read comments of visible posts" on public.comments for select
  using (exists (
    select 1 from public.posts p where p.id = post_id
      and ((p.is_demo and not p.hidden)
           or (public.is_active_member() and (not p.hidden or public.is_admin())))
  ));
drop policy if exists "create own comment" on public.comments;
create policy "create own comment" on public.comments for insert to authenticated
  with check (author_id = public.my_profile_id());
drop policy if exists "delete own comment" on public.comments;
create policy "delete own comment" on public.comments for delete to authenticated
  using (author_id = public.my_profile_id() or public.is_admin());

drop policy if exists "read hugs" on public.post_hugs;
create policy "read hugs" on public.post_hugs for select
  using (public.is_active_member());
drop policy if exists "hug as self" on public.post_hugs;
create policy "hug as self" on public.post_hugs for insert to authenticated
  with check (profile_id = public.my_profile_id());
drop policy if exists "unhug as self" on public.post_hugs;
create policy "unhug as self" on public.post_hugs for delete to authenticated
  using (profile_id = public.my_profile_id());

-- The creator must be able to read her brand new conversation before
-- the member rows exist. Without created_by here, opening a private
-- chat failed: the insert asked for the new row back, she was not a
-- member yet, and row level security rolled the whole thing back, so
-- tapping לדבר איתה or לכתוב לה never opened a chat. The member
-- insert policy below also looks the conversation up through this
-- policy, so it needs the same door.
drop policy if exists "read own conversations" on public.conversations;
create policy "read own conversations" on public.conversations for select to authenticated
  using (public.is_member(id) or created_by = public.my_profile_id());
drop policy if exists "create conversation" on public.conversations;
create policy "create conversation" on public.conversations for insert to authenticated
  with check (created_by = public.my_profile_id());

drop policy if exists "read members of own conversations" on public.conversation_members;
create policy "read members of own conversations" on public.conversation_members for select to authenticated
  using (public.is_member(conversation_id));
drop policy if exists "join as self" on public.conversation_members;
drop policy if exists "creator or admin adds members" on public.conversation_members;
create policy "creator or admin adds members" on public.conversation_members for insert to authenticated
  with check (
    public.is_admin()
    or exists (select 1 from public.conversations c
               where c.id = conversation_id and c.created_by = public.my_profile_id())
  );

drop policy if exists "read messages of own conversations" on public.messages;
create policy "read messages of own conversations" on public.messages for select to authenticated
  using (public.is_member(conversation_id));
drop policy if exists "send as self to own conversation" on public.messages;
create policy "send as self to own conversation" on public.messages for insert to authenticated
  with check (sender_id = public.my_profile_id() and public.is_member(conversation_id));

drop policy if exists "own diary only" on public.diary_entries;
create policy "own diary only" on public.diary_entries for all to authenticated
  using (profile_id = public.my_profile_id())
  with check (profile_id = public.my_profile_id());

drop policy if exists "own food tracker only" on public.food_entries;
create policy "own food tracker only" on public.food_entries for all to authenticated
  using (profile_id = public.my_profile_id())
  with check (profile_id = public.my_profile_id());

drop policy if exists "report as self" on public.reports;
create policy "report as self" on public.reports for insert to authenticated
  with check (reporter_id = public.my_profile_id());
drop policy if exists "admin reads reports" on public.reports;
create policy "admin reads reports" on public.reports for select to authenticated
  using (public.is_admin());
drop policy if exists "admin updates reports" on public.reports;
create policy "admin updates reports" on public.reports for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Notifications are personal: only the recipient reads them and marks
-- them read. Rows are created by the notify_comment trigger only.
drop policy if exists "own notifications only" on public.notifications;
create policy "own notifications only" on public.notifications for select to authenticated
  using (recipient_id = public.my_profile_id());
drop policy if exists "mark own notifications read" on public.notifications;
create policy "mark own notifications read" on public.notifications for update to authenticated
  using (recipient_id = public.my_profile_id())
  with check (recipient_id = public.my_profile_id());

drop policy if exists "buddy requests mine" on public.buddy_requests;
create policy "buddy requests mine" on public.buddy_requests for select to authenticated
  using (from_id = public.my_profile_id() or to_id = public.my_profile_id());
drop policy if exists "send buddy request as self" on public.buddy_requests;
create policy "send buddy request as self" on public.buddy_requests for insert to authenticated
  with check (from_id = public.my_profile_id());
drop policy if exists "answer buddy request" on public.buddy_requests;
create policy "answer buddy request" on public.buddy_requests for update to authenticated
  using (to_id = public.my_profile_id()) with check (to_id = public.my_profile_id());

-- ---------- table privileges ----------
-- RLS policies alone are not enough. Newer Supabase projects do not
-- expose SQL Editor tables to the Data API automatically, so without
-- these grants every read fails with permission denied (42501) and
-- the app stops right after tapping the join button, even though
-- join_pilot already created the profile. RLS above still decides
-- which rows each role can actually see or change. Safe to rerun:
-- grants never delete data, and an entry already created on a phone
-- opens on refresh after this runs, with no new registration.
grant usage on schema public to anon, authenticated;
grant select on public.profiles, public.app_settings, public.rooms,
  public.posts, public.comments to anon;
grant select, update on public.profiles to authenticated;
grant select, update on public.app_settings to authenticated;
grant select, insert, update, delete on public.rooms to authenticated;
grant select, insert, update, delete on public.posts to authenticated;
grant select, insert, delete on public.comments to authenticated;
grant select, insert, delete on public.post_hugs to authenticated;
grant select, insert on public.conversations to authenticated;
grant select, insert on public.conversation_members to authenticated;
grant select, insert on public.messages to authenticated;
grant select, insert, update, delete on public.diary_entries to authenticated;
grant select, insert, update, delete on public.food_entries to authenticated;
grant select, insert, update on public.reports to authenticated;
grant select, insert, update on public.buddy_requests to authenticated;
grant select, update on public.notifications to authenticated;
grant execute on function public.my_profile_id(),
  public.is_active_member(), public.is_admin(), public.is_member(uuid)
  to anon, authenticated;

-- ---------- demo seed (fictional women, clearly marked is_demo) ----------
insert into public.rooms (id, slug, name, description, stage, sort_order) values
  ('10000000-0000-4000-8000-000000000001', 'starting', 'תחילת הדרך', 'שאלות ראשונות בלי בושה ובלי שיפוט', 'תחילת הדרך', 1),
  ('10000000-0000-4000-8000-000000000002', 'iui', 'הזרעות IUI', 'מעקב הזרעה והמתנה לבשורה טובה', 'הזרעה', 2),
  ('10000000-0000-4000-8000-000000000003', 'ivf', 'IVF', 'גירוי שאיבה החזרה והמתנה יחד', 'סבב IVF פעיל', 3),
  ('10000000-0000-4000-8000-000000000004', 'waiting', 'המתנה לבטא', 'הימים הארוכים של ההמתנה לתוצאה', 'ממתינה לתוצאות', 4),
  ('10000000-0000-4000-8000-000000000005', 'single', 'יחידניות בדרך לאימהות', 'תמיכה שיתוף והכוונה בדרך לאימהות', 'כללי', 5),
  ('10000000-0000-4000-8000-000000000006', 'pride', 'הקהילה הגאה', 'נשים וזוגות בדרך להורות', 'כללי', 6),
  ('10000000-0000-4000-8000-000000000007', 'between', 'בין סבבים', 'לנשום להתאושש ולתכנן את הצעד הבא', 'בין סבבים', 7),
  ('10000000-0000-4000-8000-000000000008', 'after-loss', 'אחרי אובדן', 'מרחב עדין לכאב ולתקווה שממשיכה', 'אחרי אובדן', 8),
  ('10000000-0000-4000-8000-000000000009', 'faith', 'אמונה ותפילה', 'חיזוק רוחני למי שמבקשת אותו', 'כללי', 9),
  ('10000000-0000-4000-8000-000000000010', 'body', 'תזונה וגוף', 'אוכל תנועה ושינה בתוך הטיפולים', 'כללי', 10)
on conflict (id) do update set
  slug = excluded.slug, name = excluded.name,
  description = excluded.description, stage = excluded.stage,
  sort_order = excluded.sort_order;

insert into public.profiles (id, name, alias, stage, path, community, city, bio, color, available_now, is_demo) values
  ('20000000-0000-4000-8000-000000000001', 'שני', 'שני', 'בין סבבים', 'IVF', 'חילונית', 'תל אביב', 'מקימת לצידך ומנהלת הפיילוט. מאמינה שאף אחת לא צריכה לעבור את זה לבד.', '#6D28B8', true, true),
  ('20000000-0000-4000-8000-000000000002', 'נועה', 'נועה מהצפון', 'סבב IVF פעיל', 'IVF', 'מסורתית', 'חיפה', 'בסבב שלישי. כאן בשביל מי שצריכה אוזן בלילה.', '#F26D8D', true, true),
  ('20000000-0000-4000-8000-000000000003', 'מיכל', 'מיכל', 'ממתינה לתוצאות', 'IVF', 'דתית', 'ירושלים', 'מחכה לבטא ומנסה לנשום. אוהבת מילים טובות ותפילה שקטה.', '#8B5CF6', true, true),
  ('20000000-0000-4000-8000-000000000004', 'הילה', 'הילה', 'תחילת הדרך', 'הזרעה', 'חילונית', 'רמת גן', 'רק התחלתי ויש לי המון שאלות. שמחה שמצאתי בית.', '#F59E6C', false, true),
  ('20000000-0000-4000-8000-000000000005', 'רותם', 'רותם', 'אחרי אובדן', 'IVF', 'מסורתית', 'באר שבע', 'לומדת לקום מחדש בקצב שלי. כאן גם כדי לתת וגם כדי לקבל.', '#7C3AED', true, true),
  ('20000000-0000-4000-8000-000000000006', 'יעל', 'יעל', 'הריון אחרי טיפולים', 'IVF', 'דתית', 'מודיעין', 'אחרי דרך ארוכה. נשארת כאן כדי להחזיק תקווה לאחרות.', '#FBBF24', false, true),
  ('20000000-0000-4000-8000-000000000007', 'טל', 'טל', 'שימור פוריות', 'שימור פוריות', 'חילונית', 'הרצליה', 'מקפיאה ביציות ובונה עתיד בקצב שלי.', '#EC4899', true, true),
  ('20000000-0000-4000-8000-000000000008', 'אביגיל', 'אביגיל', 'סבב IVF פעיל', 'תרומת ביצית', 'חרדית', 'בני ברק', 'מבקשת פרטיות מלאה ושיחה עדינה. תודה על המקום הבטוח.', '#A78BFA', false, true)
on conflict (id) do nothing;

-- Fictional short-profile details for the demo women only.
update public.profiles set age_range = v.age_range, marital_status = v.marital_status,
  looking_for = v.looking_for
from (values
  ('20000000-0000-4000-8000-000000000001'::uuid, '36 עד 40', 'יחידנית', 'ללוות נשים במסע ולבנות קהילה חמה'),
  ('20000000-0000-4000-8000-000000000002'::uuid, '31 עד 35', 'בזוגיות', 'אוזן קשבת בלילות של המתנה'),
  ('20000000-0000-4000-8000-000000000003'::uuid, '26 עד 30', 'נשואה', 'חיזוק ותפילה יחד'),
  ('20000000-0000-4000-8000-000000000004'::uuid, '31 עד 35', 'יחידנית', 'מידע וניסיון ממי שכבר עברה את זה'),
  ('20000000-0000-4000-8000-000000000005'::uuid, '36 עד 40', 'בזוגיות', 'חברה למסע שמבינה בלי הסברים'),
  ('20000000-0000-4000-8000-000000000006'::uuid, '41 עד 45', 'נשואה', 'להחזיק תקווה לאחרות'),
  ('20000000-0000-4000-8000-000000000007'::uuid, '26 עד 30', 'יחידנית', 'נשים שמקפיאות ביציות כמוני'),
  ('20000000-0000-4000-8000-000000000008'::uuid, '31 עד 35', 'נשואה', 'שיחה עדינה ופרטיות מלאה')
) as v(id, age_range, marital_status, looking_for)
where public.profiles.id = v.id and public.profiles.is_demo;

insert into public.posts (id, room_id, author_id, body, is_demo) values
  ('30000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000003', '20000000-0000-4000-8000-000000000002', 'מחר שאיבה. אני יודעת את כל השלבים בעל פה ועדיין הלב דופק. מי ערה איתי הערב?', true),
  ('30000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000004', '20000000-0000-4000-8000-000000000003', 'יום חמישי להמתנה. כל תחושה בגוף הופכת לסיפור. מנסה לא לבדוק ולא מצליחה. חזקו אותי.', true),
  ('30000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000008', '20000000-0000-4000-8000-000000000005', 'היום הרשיתי לעצמי לבכות בלי להסביר לאף אחד למה. מחר יום חדש.', true),
  ('30000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000004', 'קיבלתי את הפרוטוקול הראשון וזה נראה כמו שפה אחרת. מה הדבר הראשון שעזר לכן להבין?', true),
  ('30000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000009', '20000000-0000-4000-8000-000000000006', 'יש רגעים שהתפילה היא הדבר היחיד שמחזיק אותי. שולחת כוח לכל מי שמחכה הערב.', true),
  ('30000000-0000-4000-8000-000000000006', '10000000-0000-4000-8000-000000000010', '20000000-0000-4000-8000-000000000007', 'הכנתי מרק חם ויצאתי להליכה קצרה. הגוף שלי עובד קשה ומגיע לו תודה.', true),
  ('30000000-0000-4000-8000-000000000007', '10000000-0000-4000-8000-000000000007', '20000000-0000-4000-8000-000000000008', 'מבקשת להישאר בעילום שם מלא. רק רציתי לומר תודה שיש מקום כזה.', true)
on conflict (id) do nothing;

insert into public.comments (id, post_id, author_id, body) values
  ('40000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000003', 'אני כאן. מחר בבוקר אחשוב עלייך ואשלח חיבוק. את לא לבד בזה.'),
  ('40000000-0000-4000-8000-000000000002', '30000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000002', 'ההמתנה היא הטיפול הכי קשה. אנחנו מחזיקות איתך את הימים האלה.'),
  ('40000000-0000-4000-8000-000000000003', '30000000-0000-4000-8000-000000000004', '20000000-0000-4000-8000-000000000002', 'ברוכה הבאה. שאלי הכול. אין שאלה קטנה מדי כאן.'),
  ('40000000-0000-4000-8000-000000000004', '30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000005', 'הדפיקות האלה מוכרות לי. נשימה אחת בכל פעם.')
on conflict (id) do nothing;

-- The group chat exists from the start. Women are added as they join.
insert into public.conversations (id, kind, title)
values ('50000000-0000-4000-8000-000000000001', 'group', 'צ׳אט המתנה לבטא')
on conflict (id) do nothing;
