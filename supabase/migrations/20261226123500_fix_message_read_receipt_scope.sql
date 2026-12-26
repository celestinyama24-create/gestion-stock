-- Correctly correlate the message-read policy to the outer receipt row.
drop policy if exists boutique_message_reads_insert_self on public.boutique_message_reads;
create policy boutique_message_reads_insert_self on public.boutique_message_reads
for insert to authenticated
with check (
  user_id=(select auth.uid())
  and private.is_boutique_member(boutique_id)
  and exists (
    select 1 from public.boutique_messages m
    where m.id=message_id
      and m.boutique_id=boutique_message_reads.boutique_id
      and m.user_id<>(select auth.uid())
  )
);

create unique index if not exists boutique_notifications_recipient_message_uidx
on public.boutique_notifications(recipient_id,message_id)
where message_id is not null;
