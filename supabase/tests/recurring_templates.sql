-- Synthetic records only; every change is rolled back.
begin;
insert into auth.users(id) values ('11111111-1111-4111-8111-111111111111'),('22222222-2222-4222-8222-222222222222');
insert into public.accounts(id,user_id,name,kind,currency,opening) values
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Test bank','Bank','IRT',0),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','22222222-2222-4222-8222-222222222222','Other bank','Bank','IRT',0);
set local role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
select public.save_recurring_template(jsonb_build_object('id','cccccccc-cccc-4ccc-8ccc-cccccccccccc','title','Rent','category','Home','account_id','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','amount',100,'kind','bill','day_of_month',31,'start_date',current_date));
do $$ begin
 if (select count(*) from public.recurring_templates)<>1 then raise exception 'Owner read failed'; end if;
 if (select (public.read_ledger()->'templates')->0->>'title')<>'Rent' then raise exception 'Ledger read missing templates'; end if;
 begin
  perform public.save_recurring_template(jsonb_build_object('id','dddddddd-dddd-4ddd-8ddd-dddddddddddd','title','Cross owner','category','Home','account_id','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','amount',100,'kind','bill','day_of_month',1,'start_date',current_date));
  raise exception 'Cross-owner account accepted';
 exception when foreign_key_violation then null; when raise_exception then if sqlerrm='Cross-owner account accepted' then raise; end if; end;
 update public.recurring_templates set active=false where id='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
 if (select active from public.recurring_templates) then raise exception 'Owner stop failed'; end if;
 update public.recurring_templates set skipped=(jsonb_populate_record(null::public.recurring_templates,'{"skipped":["2027-02-10","2027-03-01"]}'::jsonb)).skipped where id='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
 if (select skipped from public.recurring_templates) <> array['2027-02-10'::date,'2027-03-01'::date] then raise exception 'Owner skip failed'; end if;
 if (select (public.read_ledger()->'templates')->0->'skipped') <> '["2027-02-10", "2027-03-01"]'::jsonb then raise exception 'Ledger skipped missing'; end if;
 perform public.save_recurring_template(jsonb_build_object('id','cccccccc-cccc-4ccc-8ccc-cccccccccccc','title','Rent 2','category','Home','account_id','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','amount',100,'kind','bill','day_of_month',31,'start_date',current_date));
 if (select skipped from public.recurring_templates) <> array['2027-02-10'::date,'2027-03-01'::date] then raise exception 'Save dropped skipped dates'; end if;
end; $$;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',true);
do $$ begin
 if exists(select 1 from public.recurring_templates) then raise exception 'Cross-owner read leaked'; end if;
 if (select public.read_ledger()->'templates') <> '[]'::jsonb then raise exception 'Cross-owner ledger leaked'; end if;
 begin
  perform public.save_recurring_template(jsonb_build_object('id','cccccccc-cccc-4ccc-8ccc-cccccccccccc','title','Hijack','category','Home','account_id','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','amount',100,'kind','bill','day_of_month',1,'start_date',current_date));
 exception when others then null; end;
 if (select count(*) from public.recurring_templates where title='Hijack')<>0 then raise exception 'Cross-owner overwrite accepted'; end if;
 update public.recurring_templates set active=false where id='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
 if found then raise exception 'Cross-owner edit accepted'; end if;
 delete from public.recurring_templates where id='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
 if found then raise exception 'Cross-owner delete accepted'; end if;
 update public.recurring_templates set skipped=array['2027-04-01'::date] where id='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
 if found then raise exception 'Cross-owner skip accepted'; end if;
end; $$;
reset role;
do $$ begin
 if (select title from public.recurring_templates where id='cccccccc-cccc-4ccc-8ccc-cccccccccccc')<>'Rent 2' then raise exception 'Cross-owner overwrite changed the template'; end if;
 if (select skipped from public.recurring_templates where id='cccccccc-cccc-4ccc-8ccc-cccccccccccc') <> array['2027-02-10'::date,'2027-03-01'::date] then raise exception 'Cross-owner skip changed the template'; end if;
end; $$;
set local role anon;
do $$ begin
 begin perform 1 from public.recurring_templates; raise exception 'Anonymous read permitted'; exception when insufficient_privilege then null; end;
end; $$;
rollback;
