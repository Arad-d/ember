begin;
create table public.recurring_templates (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 title text not null check(length(trim(title)) between 1 and 120),
 category text not null,
 account_id uuid not null,
 amount bigint not null check(amount > 0 and amount <= 9000000000000),
 kind text not null check(kind in ('bill','income')),
 day_of_month int not null check(day_of_month between 1 and 31),
 start_date date not null,
 active boolean not null default true,
 skipped date[] not null default '{}',
 created_at timestamptz not null default now(),
 foreign key(account_id,user_id) references public.accounts(id,user_id)
);
create index recurring_templates_owner on public.recurring_templates(user_id);
create index recurring_templates_account on public.recurring_templates(account_id,user_id);
alter table public.recurring_templates enable row level security;
revoke all on public.recurring_templates from public,anon,authenticated;
grant select,insert,update,delete on public.recurring_templates to authenticated;
create policy templates_read on public.recurring_templates for select to authenticated using ((select auth.uid()) = user_id);
create policy templates_add on public.recurring_templates for insert to authenticated with check ((select auth.uid()) = user_id);
create policy templates_edit on public.recurring_templates for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy templates_remove on public.recurring_templates for delete to authenticated using ((select auth.uid()) = user_id);

create function public.save_recurring_template(payload jsonb) returns void
language plpgsql security invoker set search_path = '' as $$
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 insert into public.recurring_templates(id,user_id,title,category,account_id,amount,kind,day_of_month,start_date,active)
 values((payload->>'id')::uuid,auth.uid(),trim(payload->>'title'),payload->>'category',(payload->>'account_id')::uuid,
 (payload->>'amount')::bigint,payload->>'kind',(payload->>'day_of_month')::int,(payload->>'start_date')::date,
 coalesce((payload->>'active')::boolean,true))
 on conflict(id) do update set title=excluded.title,category=excluded.category,account_id=excluded.account_id,
 amount=excluded.amount,kind=excluded.kind,day_of_month=excluded.day_of_month,start_date=excluded.start_date
 where recurring_templates.user_id=auth.uid();
 if not found then raise exception 'Template unavailable'; end if;
end;
$$;
revoke all on function public.save_recurring_template(jsonb) from public,anon;
grant execute on function public.save_recurring_template(jsonb) to authenticated;

create or replace function public.read_ledger() returns jsonb language sql stable security invoker set search_path='' as $$
select jsonb_build_object(
 'accounts',coalesce((select jsonb_agg(a order by a.created_at) from public.accounts a where a.user_id=(select auth.uid())),'[]'::jsonb),
 'entries',coalesce((select jsonb_agg(e order by e.date desc,e.created_at desc) from public.entries e where e.user_id=(select auth.uid())),'[]'::jsonb),
 'reminders',coalesce((select jsonb_agg(r order by r.due_date,r.created_at) from public.expense_reminders r where r.user_id=(select auth.uid())),'[]'::jsonb),
 'expected_income',coalesce((select jsonb_agg(i order by i.due_date,i.created_at) from public.expected_income i where i.user_id=(select auth.uid())),'[]'::jsonb),
 'plan_settings',coalesce((select jsonb_agg(p) from public.plan_settings p where p.user_id=(select auth.uid())),'[]'::jsonb),
 'savings_goals',coalesce((select jsonb_agg(g order by g.created_at) from public.savings_goals g where g.user_id=(select auth.uid())),'[]'::jsonb),
 'templates',coalesce((select jsonb_agg(t order by t.created_at) from public.recurring_templates t where t.user_id=(select auth.uid())),'[]'::jsonb)
); $$;
revoke all on function public.read_ledger() from public,anon;
grant execute on function public.read_ledger() to authenticated;
commit;
