-- Which accounts have activated their email. Rows are only written by the
-- activate-account Edge Function, after it checks the code from the email.
create table public.account_activations (
    user_id uuid primary key references auth.users(id) on delete cascade,
    activated_at timestamptz not null default now()
);

alter table public.account_activations enable row level security;

-- Users can only check their own status. No insert/update policy, so the
-- app can't mark itself as activated.
create policy "Users can see their own activation"
on public.account_activations
for select
to authenticated
using (user_id = auth.uid());

-- Accounts made before this feature count as activated.
insert into public.account_activations (user_id)
select id from auth.users
on conflict do nothing;