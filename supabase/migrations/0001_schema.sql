-- شش‌دنگ: اسکیمای کامل (استخراج‌شده از پروژه‌ی اصلی)
create extension if not exists pg_net;

create table public.units (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner text,
  created_at timestamptz default now(),
  residents int not null default 1 check (residents >= 1 and residents <= 99),
  is_vacant boolean not null default false
);

create table public.profiles (
  id uuid primary key references auth.users(id),
  unit_id uuid unique references public.units(id),
  is_manager boolean not null default false,
  display_name text,
  created_at timestamptz default now()
);

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text,
  date date not null,
  note text,
  created_by uuid references auth.users(id),
  created_at timestamptz default now(),
  split_mode text not null default 'equal' check (split_mode in ('equal','per_person','manual')),
  source text not null default 'split' check (source in ('split','fund')),
  amount numeric
);

create table public.expense_shares (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid references public.expenses(id),
  unit_id uuid references public.units(id),
  amount_due numeric not null default 0,
  paid_amount numeric not null default 0,
  paid_date date,
  method text,
  note text
);

create table public.goals (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  target_amount numeric not null,
  deadline date,
  note text,
  created_by uuid references auth.users(id),
  created_at timestamptz default now()
);

create table public.goal_contributions (
  id uuid primary key default gen_random_uuid(),
  goal_id uuid references public.goals(id),
  amount numeric not null,
  date date not null,
  source text,
  note text,
  created_at timestamptz default now(),
  from_fund boolean not null default false
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  type text not null check (type in ('public','private')),
  from_unit uuid not null references public.units(id),
  to_unit uuid references public.units(id),
  text text not null,
  created_at timestamptz default now()
);

create table public.app_settings (
  id int primary key default 1 check (id = 1),
  building_name text not null default 'ساختمان من',
  monthly_charge numeric not null default 0
);

create table public.fund_charges (
  id uuid primary key default gen_random_uuid(),
  period text not null check (period ~ '^[0-9]{4}-[0-9]{2}$'),
  unit_id uuid not null references public.units(id),
  amount_due numeric not null check (amount_due >= 0),
  created_at timestamptz default now(),
  unique (period, unit_id)
);
create index fund_charges_period_idx on public.fund_charges(period);

create table public.fund_payments (
  id uuid primary key default gen_random_uuid(),
  unit_id uuid not null references public.units(id),
  period text not null check (period ~ '^[0-9]{4}-[0-9]{2}$'),
  amount numeric not null check (amount > 0),
  paid_date date not null,
  method text,
  note text,
  created_at timestamptz default now()
);
create index fund_payments_unit_idx on public.fund_payments(unit_id);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('expense_declared','expense_paid','fund_expense','charge_issued','charge_paid')),
  title text,
  amount numeric,
  unit_id uuid references public.units(id),
  unit_name text,
  ref_id uuid,
  event_date date,
  period text check (period is null or period ~ '^[0-9]{4}-[0-9]{2}$'),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  pushed_at timestamptz
);
create index notifications_created_idx on public.notifications(created_at desc);

create table public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id),
  unit_id uuid references public.units(id),
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now()
);

create table public.push_config (
  id int primary key check (id = 1),
  vapid_public text not null,
  vapid_private text not null,
  subject text not null
);

create table public.attachments (
  id uuid primary key default gen_random_uuid(),
  owner_type text not null check (owner_type in ('expense','share','fund_payment')),
  owner_id uuid not null,
  path text not null unique,
  name text not null,
  mime text,
  size int,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index attachments_owner_idx on public.attachments(owner_type, owner_id);

-- توابع
create or replace function public.is_manager() returns boolean
language sql stable security definer as $$
  select coalesce((select is_manager from public.profiles where id = auth.uid()), false);
$$;

create or replace function public.my_unit() returns uuid
language sql stable security definer as $$
  select unit_id from public.profiles where id = auth.uid();
$$;

create or replace function public.release_manager() returns void
language sql security definer as $$
  update public.profiles set is_manager = false where id = auth.uid();
$$;

create or replace function public.claim_manager() returns boolean
language plpgsql security definer as $$
declare already boolean;
begin
  select exists(select 1 from public.profiles where is_manager = true) into already;
  if already then return false;
  else
    update public.profiles set is_manager = true where id = auth.uid();
    return true;
  end if;
end;
$$;

-- RLS
alter table public.units enable row level security;
alter table public.profiles enable row level security;
alter table public.expenses enable row level security;
alter table public.expense_shares enable row level security;
alter table public.goals enable row level security;
alter table public.goal_contributions enable row level security;
alter table public.messages enable row level security;
alter table public.app_settings enable row level security;
alter table public.fund_charges enable row level security;
alter table public.fund_payments enable row level security;
alter table public.notifications enable row level security;
alter table public.push_subscriptions enable row level security;
alter table public.push_config enable row level security;
alter table public.attachments enable row level security;

create policy units_select on public.units for select to authenticated using (true);
create policy units_write on public.units for all to authenticated using (is_manager()) with check (is_manager());
create policy profiles_select on public.profiles for select to authenticated using (true);
create policy profiles_insert_self on public.profiles for insert to authenticated with check (id = auth.uid() and is_manager = false);
create policy expenses_select on public.expenses for select to authenticated using (true);
create policy expenses_write on public.expenses for all to authenticated using (is_manager()) with check (is_manager());
create policy shares_select on public.expense_shares for select to authenticated using (true);
create policy shares_write on public.expense_shares for all to authenticated using (is_manager()) with check (is_manager());
create policy goals_select on public.goals for select to authenticated using (true);
create policy goals_write on public.goals for all to authenticated using (is_manager()) with check (is_manager());
create policy contrib_select on public.goal_contributions for select to authenticated using (true);
create policy contrib_write on public.goal_contributions for all to authenticated using (is_manager()) with check (is_manager());
create policy messages_select on public.messages for select to authenticated using (type = 'public' or from_unit = my_unit() or to_unit = my_unit());
create policy messages_insert on public.messages for insert to authenticated with check (from_unit = my_unit());
create policy settings_select on public.app_settings for select to authenticated using (true);
create policy settings_write on public.app_settings for update to authenticated using (is_manager()) with check (is_manager());
create policy fund_charges_select on public.fund_charges for select using (true);
create policy fund_charges_write on public.fund_charges for all using (is_manager()) with check (is_manager());
create policy fund_payments_select on public.fund_payments for select using (true);
create policy fund_payments_write on public.fund_payments for all using (is_manager()) with check (is_manager());
create policy notifications_select on public.notifications for select to authenticated using (true);
create policy notifications_insert on public.notifications for insert to authenticated with check (is_manager());
create policy push_sub_select on public.push_subscriptions for select to authenticated using (user_id = auth.uid());
create policy push_sub_insert on public.push_subscriptions for insert to authenticated with check (user_id = auth.uid());
create policy push_sub_update on public.push_subscriptions for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy push_sub_delete on public.push_subscriptions for delete to authenticated using (user_id = auth.uid());
create policy attachments_select on public.attachments for select to authenticated using (true);
create policy attachments_insert on public.attachments for insert to authenticated with check (is_manager());
create policy attachments_delete on public.attachments for delete to authenticated using (is_manager());
-- push_config: بدون policy (فقط service role از Edge Function می‌خواند)

-- Storage: بکت خصوصی پیوست‌ها
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('attachments','attachments',false,8388608,
  array['image/jpeg','image/png','image/webp','image/gif','image/heic','image/heif','application/pdf'])
on conflict (id) do nothing;

create policy att_obj_select on storage.objects for select to authenticated using (bucket_id = 'attachments');
create policy att_obj_insert on storage.objects for insert to authenticated with check (bucket_id = 'attachments' and is_manager());
create policy att_obj_delete on storage.objects for delete to authenticated using (bucket_id = 'attachments' and is_manager());
