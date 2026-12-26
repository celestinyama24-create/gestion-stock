-- The chat table was originally created outside the migration history.
-- Include it here so a clean database can replay the notification migration.
create table if not exists public.boutique_messages (
  id uuid primary key default gen_random_uuid(),
  boutique_id uuid not null references public.boutiques(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  sender_email text not null,
  content text not null,
  created_at timestamptz not null default now(),
  constraint boutique_messages_content_check
    check (char_length(trim(both from content)) >= 1 and char_length(trim(both from content)) <= 2000)
);

create index if not exists boutique_messages_boutique_created_idx
  on public.boutique_messages (boutique_id, created_at desc);

alter table public.boutique_messages enable row level security;

drop policy if exists "Members can read boutique messages" on public.boutique_messages;
create policy "Members can read boutique messages"
  on public.boutique_messages for select to authenticated
  using (public.is_boutique_member(boutique_id));

drop policy if exists "Editors can send boutique messages" on public.boutique_messages;
create policy "Editors can send boutique messages"
  on public.boutique_messages for insert to authenticated
  with check (
    user_id = auth.uid()
    and public.can_edit_boutique(boutique_id)
    and sender_email = coalesce(auth.jwt() ->> 'email', '')
  );

grant select, insert on public.boutique_messages to authenticated;

do $$
begin
  alter publication supabase_realtime add table public.boutique_messages;
exception when duplicate_object then
  null;
end $$;

create table if not exists public.boutique_notifications (
  id uuid primary key default gen_random_uuid(),
  boutique_id uuid not null references public.boutiques(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  message_id uuid references public.boutique_messages(id) on delete cascade,
  title text not null default 'Nouveau message',
  body text not null,
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  constraint boutique_notifications_recipient_message_unique unique (recipient_id, message_id)
);

create index if not exists boutique_notifications_recipient_created_idx
  on public.boutique_notifications (recipient_id, created_at desc);
create index if not exists boutique_notifications_unread_idx
  on public.boutique_notifications (recipient_id, is_read);

alter table public.boutique_notifications enable row level security;

drop policy if exists "Members read own boutique notifications" on public.boutique_notifications;
create policy "Members read own boutique notifications"
  on public.boutique_notifications for select to authenticated
  using (
    recipient_id = auth.uid()
    and public.is_boutique_member(boutique_id)
  );

drop policy if exists "Members mark own boutique notifications read" on public.boutique_notifications;
create policy "Members mark own boutique notifications read"
  on public.boutique_notifications for update to authenticated
  using (
    recipient_id = auth.uid()
    and public.is_boutique_member(boutique_id)
  )
  with check (
    recipient_id = auth.uid()
    and public.is_boutique_member(boutique_id)
  );

grant select, update on public.boutique_notifications to authenticated;

create or replace function public.notify_boutique_members_new_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender text;
  v_body text;
begin
  v_sender := coalesce(nullif(trim(new.sender_email), ''), 'Un membre');
  v_body := left(trim(new.content), 180);
  insert into public.boutique_notifications (
    boutique_id, recipient_id, message_id, title, body
  )
  select
    new.boutique_id,
    bm.user_id,
    new.id,
    'Nouveau message · ' || v_sender,
    v_body
  from public.boutique_members bm
  where bm.boutique_id = new.boutique_id
    and bm.user_id <> new.user_id
  on conflict (recipient_id, message_id) do nothing;

  return new;
end;
$$;

drop trigger if exists trigger_notify_boutique_members_new_message on public.boutique_messages;
create trigger trigger_notify_boutique_members_new_message
  after insert on public.boutique_messages
  for each row execute function public.notify_boutique_members_new_message();

do $$
begin
  alter publication supabase_realtime add table public.boutique_notifications;
exception when duplicate_object then
  null;
end $$;
