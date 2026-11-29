-- Keep the recipient's email on each share so the owner can see who has
-- access (the app can't read auth.users directly).
alter table public.shares add column if not exists recipient_email text;

-- The database fills it in from the real account, so the app can't fake it.
create or replace function public.set_share_recipient_email()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    select email into new.recipient_email
    from auth.users
    where id = new.recipient_id;
    return new;
end;
$$;

drop trigger if exists set_share_recipient_email on public.shares;
create trigger set_share_recipient_email
    before insert or update of recipient_id on public.shares
    for each row
    execute function public.set_share_recipient_email();

-- Fill in emails for shares made before this column existed.
update public.shares s
set recipient_email = u.email
from auth.users u
where u.id = s.recipient_id
  and s.recipient_email is null;