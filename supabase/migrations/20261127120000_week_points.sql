-- Eetpunten per week in plaats van per maand.
--
-- Weektegoed = jaarbudget ÷ 52 (per persoon 140, 120 of 100, zoals in het eetpuntendocument).
-- Een week loopt van maandag 00:00 tot en met zondag (Europe/Amsterdam). Wat je in een week niet
-- gebruikt schuift door; het jaar begint opnieuw op de maandag van week 1 (de week met 4 januari),
-- zodat elke week bij precies één jaar hoort. Opbouw begint in de week met de 1e van de startmaand.
-- Voorschot: hooguit één keer het tegoed van volgende week, en niet in de week direct na een voorschot.

-- ---------------------------------------------------------------------------
-- Voorschotten per week (maandag) in plaats van per maand
-- ---------------------------------------------------------------------------
alter table public.advances drop constraint if exists advances_month_check;
alter table public.advances rename column month to week;
update public.advances set week = date_trunc('week', week)::date;
alter table public.advances add constraint advances_week_check check (extract(isodow from week) = 1);

-- ---------------------------------------------------------------------------
-- Hulpfuncties
-- ---------------------------------------------------------------------------
create or replace function public.week_allowance(budget int)
returns int
language sql
immutable
set search_path = ''
as $$
  select round(budget::numeric / 52)::int
$$;

-- Maandag van week 1 van (ISO-)jaar y: de week met 4 januari.
create or replace function public.iso_year_start(y int)
returns date
language sql
immutable
set search_path = ''
as $$
  select date_trunc('week', make_date(y, 1, 4))::date
$$;

drop function if exists public.month_allowance(int, int);

-- ---------------------------------------------------------------------------
-- Saldo-overzicht van een huishouden op moment `at`
-- ---------------------------------------------------------------------------
create or replace function public.household_balance(h uuid, at timestamptz default now())
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  local_ts timestamp := at at time zone 'Europe/Amsterdam';
  this_week date := date_trunc('week', local_ts)::date;
  y int := extract(isoyear from local_ts)::int;
  year_first date := public.iso_year_start(y);
  year_start timestamptz := year_first::timestamp at time zone 'Europe/Amsterdam';
  year_end timestamptz := public.iso_year_start(y + 1)::timestamp at time zone 'Europe/Amsterdam';
  week_start timestamptz := this_week::timestamp at time zone 'Europe/Amsterdam';
  week_end timestamptz := (this_week + 7)::timestamp at time zone 'Europe/Amsterdam';
  hh_start date;
  first_week date;
  j int;
  w int;
  weeks int;
  accrued int;
  adv_this int;
  adv_prev int;
  adv_carry int;
  spent_y int;
  spent_w int;
  allowance int;
  budget_w int;
  avail int;
begin
  if coalesce((select auth.role()), '') in ('authenticated', 'anon')
     and not (public.is_admin() or h = public.my_household_id()) then
    raise exception 'Geen toegang tot dit huishouden' using errcode = '42501';
  end if;

  select start_month into hh_start from public.households where id = h;
  if not found then
    return null;
  end if;

  j := public.household_year_budget(h);
  w := public.week_allowance(j);

  -- Opbouw vanaf de week met de startdatum, maar nooit van vóór het begin van dit jaar.
  first_week := greatest(date_trunc('week', hh_start)::date, year_first);
  weeks := case when first_week <= this_week then (this_week - first_week) / 7 + 1 else 0 end;
  accrued := weeks * w;
  allowance := case when weeks > 0 then w else 0 end;

  select amount into adv_this from public.advances where household_id = h and week = this_week;
  select amount into adv_prev from public.advances where household_id = h and week = this_week - 7;

  -- Een voorschot in de laatste week van vorig jaar gebruikte week 1 van dit jaar al.
  -- Dat geldt het hele jaar, zolang week 1 meetelt.
  select amount into adv_carry from public.advances where household_id = h and week = year_first - 7;
  if adv_carry is not null and first_week = year_first then
    accrued := accrued - adv_carry;
  end if;

  select coalesce(sum(points * quantity), 0)::int into spent_y
  from public.scans
  where household_id = h and removed_at is null
    and created_at >= year_start and created_at < year_end;

  select coalesce(sum(points * quantity), 0)::int into spent_w
  from public.scans
  where household_id = h and removed_at is null
    and created_at >= week_start and created_at < week_end;

  budget_w := (case when adv_prev is not null then 0 else allowance end) + coalesce(adv_this, 0);
  avail := accrued + coalesce(adv_this, 0) - spent_y;

  return jsonb_build_object(
    'year_budget', j,
    'week_allowance', allowance,
    'week_budget', budget_w,
    'week_left', greatest(0, least(avail, budget_w - spent_w)),
    'accrued', accrued,
    'advance_this_week', coalesce(adv_this, 0),
    'advance_last_week', adv_prev is not null,
    'next_week_allowance', w,
    'spent_year', spent_y,
    'spent_week', spent_w,
    'available', avail,
    'can_advance', adv_this is null and adv_prev is null and weeks > 0
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Startscherm van de ledenapp: verdeling per soort eten deze week
-- ---------------------------------------------------------------------------
create or replace function public.my_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  h uuid := public.my_household_id();
  local_ts timestamp := now() at time zone 'Europe/Amsterdam';
  week_start timestamptz := date_trunc('week', local_ts) at time zone 'Europe/Amsterdam';
  v record;
  result jsonb;
begin
  if h is null then
    return jsonb_build_object('household', null, 'is_admin', public.is_admin());
  end if;

  select id, started_at into v
  from public.visits
  where household_id = h and status = 'open' and started_at > now() - interval '4 hours'
  order by started_at desc
  limit 1;

  select jsonb_build_object(
    'is_admin', public.is_admin(),
    'household', jsonb_build_object('id', hh.id, 'name', hh.name),
    'members', coalesce((
      select jsonb_agg(jsonb_build_object('name', m.name, 'age', m.age) order by m.age desc)
      from public.household_members m where m.household_id = h
    ), '[]'::jsonb),
    'balance', public.household_balance(h),
    'visit', case when v.id is null then null else jsonb_build_object(
      'id', v.id,
      'started_at', v.started_at,
      'items', coalesce((
        select jsonb_agg(jsonb_build_object(
          'scan_id', sc.id, 'product_id', p.id, 'code', p.code, 'name', p.name, 'portion', p.portion,
          'points', sc.points * sc.quantity, 'image_url', p.image_url, 'created_at', sc.created_at
        ) order by sc.created_at desc)
        from public.scans sc join public.products p on p.id = sc.product_id
        where sc.visit_id = v.id and sc.removed_at is null
      ), '[]'::jsonb),
      'points', coalesce((
        select sum(sc.points * sc.quantity) from public.scans sc
        where sc.visit_id = v.id and sc.removed_at is null
      ), 0)
    ) end,
    'categories', coalesce((
      select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'color', c.color, 'spent_week', coalesce(t.pts, 0))
                       order by c.sort, c.name)
      from public.categories c
      left join (
        select p.category_id, sum(sc.points * sc.quantity)::int as pts
        from public.scans sc join public.products p on p.id = sc.product_id
        where sc.household_id = h and sc.removed_at is null and sc.created_at >= week_start
        group by p.category_id
      ) t on t.category_id = c.id
    ), '[]'::jsonb)
  ) into result
  from public.households hh
  where hh.id = h;

  return result;
end;
$$;

-- ---------------------------------------------------------------------------
-- Registreer een gescand product; voorschot = tegoed van volgende week
-- ---------------------------------------------------------------------------
create or replace function public.register_scan(p_code text, p_use_advance boolean default false)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  h uuid := public.my_household_id();
  local_ts timestamp := now() at time zone 'Europe/Amsterdam';
  v_id uuid;
  p record;
  prod jsonb;
  taken int;
  bal jsonb;
  avail int;
  next_amt int;
  advance_ok boolean;
  adv_used boolean := false;
  new_scan uuid;
begin
  if h is null then
    return jsonb_build_object('ok', false, 'error', 'NOT_MEMBER');
  end if;

  -- Eén scan tegelijk per huishouden, zodat het saldo nooit onder nul komt.
  perform 1 from public.households where id = h for update;

  select id into v_id
  from public.visits
  where household_id = h and status = 'open' and started_at > now() - interval '4 hours'
  order by started_at desc
  limit 1;
  if v_id is null then
    return jsonb_build_object('ok', false, 'error', 'NO_VISIT');
  end if;

  select pr.id, pr.code, pr.name, pr.portion, pr.points, pr.image_url, pr.max_per_visit, c.name as category
  into p
  from public.products pr
  left join public.categories c on c.id = pr.category_id
  where pr.code = upper(trim(p_code)) and pr.active;
  if p.id is null then
    return jsonb_build_object('ok', false, 'error', 'UNKNOWN_PRODUCT');
  end if;

  prod := jsonb_build_object(
    'id', p.id, 'code', p.code, 'name', p.name, 'portion', p.portion,
    'points', p.points, 'image_url', p.image_url, 'category', p.category
  );

  if p.max_per_visit is not null then
    select coalesce(sum(quantity), 0) into taken
    from public.scans
    where visit_id = v_id and product_id = p.id and removed_at is null;
    if taken >= p.max_per_visit then
      return jsonb_build_object('ok', false, 'error', 'MAX_REACHED', 'product', prod, 'max', p.max_per_visit);
    end if;
  end if;

  bal := public.household_balance(h);
  avail := (bal ->> 'available')::int;
  next_amt := (bal ->> 'next_week_allowance')::int;

  if avail < p.points then
    advance_ok := (bal ->> 'can_advance')::boolean and avail + next_amt >= p.points;
    if p_use_advance and advance_ok then
      insert into public.advances (household_id, week, amount)
      values (h, date_trunc('week', local_ts)::date, next_amt);
      adv_used := true;
    else
      return jsonb_build_object(
        'ok', false, 'error', 'INSUFFICIENT', 'product', prod, 'balance', bal,
        'can_advance', advance_ok, 'advance_amount', next_amt
      );
    end if;
  end if;

  insert into public.scans (visit_id, household_id, product_id, user_id, points, quantity)
  values (v_id, h, p.id, (select auth.uid()), p.points, 1)
  returning id into new_scan;

  return jsonb_build_object(
    'ok', true, 'scan_id', new_scan, 'product', prod,
    'balance', public.household_balance(h), 'advance_used', adv_used
  );
end;
$$;

-- Nieuwe functies: zelfde rechten als de rest (alleen ingelogd of via de server).
revoke execute on function public.week_allowance(int) from public, anon;
revoke execute on function public.iso_year_start(int) from public, anon;
grant execute on function public.week_allowance(int) to authenticated, service_role;
grant execute on function public.iso_year_start(int) to authenticated, service_role;
