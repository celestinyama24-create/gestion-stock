create table if not exists public.boutique_message_reads (
  boutique_id uuid not null references public.boutiques(id) on delete cascade,
  message_id uuid not null references public.boutique_messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (message_id, user_id)
);
create index if not exists boutique_message_reads_boutique_idx on public.boutique_message_reads(boutique_id,message_id);
alter table public.boutique_message_reads enable row level security;
create policy "Members can view message read receipts" on public.boutique_message_reads for select to authenticated using (public.is_boutique_member(boutique_id));
create policy "Members can record their own message reads" on public.boutique_message_reads for insert to authenticated with check (
 user_id=auth.uid() and public.is_boutique_member(boutique_id) and exists (
  select 1 from public.boutique_messages m where m.id=message_id and m.boutique_id=boutique_message_reads.boutique_id and m.user_id<>auth.uid()
 )
);
revoke all on public.boutique_message_reads from anon,authenticated;
grant select,insert on public.boutique_message_reads to authenticated;
do $$ begin alter publication supabase_realtime add table public.boutique_message_reads; exception when duplicate_object then null; end $$;
