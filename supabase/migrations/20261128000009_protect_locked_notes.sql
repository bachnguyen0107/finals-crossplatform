-- Locked notes can only be deleted or shared through the note-lock function,
-- which checks the password first.
create or replace function public.note_is_locked(p_note_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select coalesce((select is_locked from public.notes where id = p_note_id), false);
$$;

revoke all on function public.note_is_locked(uuid) from public;
grant execute on function public.note_is_locked(uuid) to authenticated, service_role;

drop policy if exists "Owners can delete notes" on public.notes;
create policy "Owners can delete notes"
on public.notes
for delete
to authenticated
using (auth.uid() = owner_id and not is_locked);

drop policy if exists "Owners can manage shares" on public.shares;
create policy "Owners can manage shares"
on public.shares
for all
to authenticated
using (owner_id = auth.uid() and public.owns_note(note_id))
with check (
    owner_id = auth.uid()
    and public.owns_note(note_id)
    and not public.note_is_locked(note_id)
);