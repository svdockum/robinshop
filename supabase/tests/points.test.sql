-- Eetpuntenlogica: budget, weektegoed, doorschuiven, voorschot en registreren van scans.
begin;
create extension if not exists pgtap with schema extensions;
select plan(70);

-- ---------------------------------------------------------------------------
-- Punten per leeftijd en weektegoed
-- ---------------------------------------------------------------------------
select is(points_for_age(40), 7280, '13+ krijgt 7.280 punten per jaar');
select is(points_for_age(13), 7280, '13 jaar krijgt 7.280');
select is(points_for_age(12), 6240, '12 jaar krijgt 6.240');
select is(points_for_age(9), 6240, '9 jaar krijgt 6.240');
select is(points_for_age(8), 5200, '8 jaar krijgt 5.200');
select is(points_for_age(4), 5200, '4 jaar krijgt 5.200');
select is(points_for_age(3), 0, '3 jaar krijgt 0');

select is(week_allowance(7280), 140, '13+ krijgt 140 per week');
select is(week_allowance(6240), 120, '9 t/m 12 krijgt 120 per week');
select is(week_allowance(5200), 100, '4 t/m 8 krijgt 100 per week');
select is(week_allowance(31200), 600, '31.200 per jaar = 600 per week');
select is(week_allowance(1200), 23, 'handmatig 1.200 per jaar = 23 per week (afgerond)');

select is(iso_year_start(2026), '2025-12-29'::date, 'jaar 2026 begint op maandag 29 december 2025 (week 1)');
select is(iso_year_start(2027), '2027-01-04'::date, 'jaar 2027 begint op maandag 4 januari 2027 (week 1)');

-- ---------------------------------------------------------------------------
-- Testdata
-- ---------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'yilmaz@test.local'),
  ('00000000-0000-0000-0000-0000000000a2', 'krap@test.local');

insert into categories (id, name, color, sort) values
  ('00000000-0000-0000-0000-00000000c001', 'Testcategorie', '#115656', 99);

insert into products (id, code, name, category_id, storage, points, portion, max_per_visit) values
  ('00000000-0000-0000-0000-00000000f001', 'T1', 'Test één', '00000000-0000-0000-0000-00000000c001', 'vers', 1, '1 stuk', null),
  ('00000000-0000-0000-0000-00000000f002', 'T2', 'Test twee', '00000000-0000-0000-0000-00000000c001', 'vers', 2, '1 stuk', null),
  ('00000000-0000-0000-0000-00000000f003', 'T3', 'Test drie', '00000000-0000-0000-0000-00000000c001', 'vers', 3, '1 stuk', null),
  ('00000000-0000-0000-0000-00000000f004', 'TMAX', 'Test max', '00000000-0000-0000-0000-00000000c001', 'vers', 1, '1 stuk', 1);

insert into scan_points (id, slug, name, kind) values
  ('00000000-0000-0000-0000-00000000e001', 'test-in', 'Testingang', 'entrance'),
  ('00000000-0000-0000-0000-00000000e002', 'test-uit', 'Testkassa', 'checkout');

-- h1: familie met 2 volwassenen, kind 12, kinderen 8 en 5 → 31.200 per jaar, 600 per week
insert into households (id, name, start_month, auth_user_id) values
  ('00000000-0000-0000-0000-0000000000b1', 'Familie Test', '2026-01-01', '00000000-0000-0000-0000-0000000000a1');
insert into household_members (household_id, name, age) values
  ('00000000-0000-0000-0000-0000000000b1', 'Ouder 1', 40),
  ('00000000-0000-0000-0000-0000000000b1', 'Ouder 2', 38),
  ('00000000-0000-0000-0000-0000000000b1', 'Kind', 12),
  ('00000000-0000-0000-0000-0000000000b1', 'Kind', 8),
  ('00000000-0000-0000-0000-0000000000b1', 'Kind', 5);

select is(household_year_budget('00000000-0000-0000-0000-0000000000b1'), 31200, 'jaarbudget uit gezinsleden = 31.200');

-- h-override: handmatig budget wint
insert into households (id, name, start_month, budget_override) values
  ('00000000-0000-0000-0000-0000000000b9', 'Familie Override', '2026-01-01', 12000);
insert into household_members (household_id, age) values ('00000000-0000-0000-0000-0000000000b9', 40);
select is(household_year_budget('00000000-0000-0000-0000-0000000000b9'), 12000, 'handmatig jaarbudget overschrijft de berekening');

-- ---------------------------------------------------------------------------
-- Saldo met vaste datums (weken van maandag t/m zondag, Europe/Amsterdam)
-- ---------------------------------------------------------------------------
-- h3: start januari, 1000 punten besteed op dinsdag 10 februari
insert into households (id, name, start_month, budget_override) values
  ('00000000-0000-0000-0000-0000000000b3', 'Familie Doorschuif', '2026-01-01', 31200);
insert into visits (id, household_id, entrance_id, started_at, ended_at, status) values
  ('00000000-0000-0000-0000-0000000d0003', '00000000-0000-0000-0000-0000000000b3', '00000000-0000-0000-0000-00000000e001', '2026-02-10 10:00+01', '2026-02-10 10:30+01', 'closed');
insert into scans (visit_id, household_id, product_id, points, quantity, created_at) values
  ('00000000-0000-0000-0000-0000000d0003', '00000000-0000-0000-0000-0000000000b3', '00000000-0000-0000-0000-00000000f001', 1000, 1, '2026-02-10 10:05+01');

-- h7: scans rond de jaargrens (2027 begint op maandag 4 januari 00:00 Amsterdam)
insert into households (id, name, start_month, budget_override) values
  ('00000000-0000-0000-0000-0000000000b7', 'Familie Jaargrens', '2026-01-01', 31200);
insert into visits (id, household_id, entrance_id, started_at, ended_at, status) values
  ('00000000-0000-0000-0000-0000000d0007', '00000000-0000-0000-0000-0000000000b7', '00000000-0000-0000-0000-00000000e001', '2027-01-03 22:00+00', '2027-01-04 00:00+00', 'closed');
insert into scans (visit_id, household_id, product_id, points, quantity, created_at) values
  -- zondag 3 jan 22:30 UTC = 23:30 Amsterdam: nog het oude jaar
  ('00000000-0000-0000-0000-0000000d0007', '00000000-0000-0000-0000-0000000000b7', '00000000-0000-0000-0000-00000000f001', 7, 1, '2027-01-03 22:30+00'),
  -- zondag 3 jan 23:30 UTC = maandag 4 jan 00:30 Amsterdam: telt in het nieuwe jaar
  ('00000000-0000-0000-0000-0000000d0007', '00000000-0000-0000-0000-0000000000b7', '00000000-0000-0000-0000-00000000f001', 5, 1, '2027-01-03 23:30+00');

select is((household_balance('00000000-0000-0000-0000-0000000000b3', '2026-03-15 12:00+01')->>'accrued')::int, 6600, 'zondag 15 maart: 11 weken opgebouwd = 6.600');
select is((household_balance('00000000-0000-0000-0000-0000000000b3', '2026-03-15 12:00+01')->>'available')::int, 5600, 'zondag 15 maart: saldo 6.600 - 1.000 = 5.600 (doorgeschoven)');
select is((household_balance('00000000-0000-0000-0000-0000000000b3', '2026-03-15 12:00+01')->>'spent_week')::int, 0, '15 maart: deze week nog niets besteed');
select is((household_balance('00000000-0000-0000-0000-0000000000b3', '2026-03-15 12:00+01')->>'week_left')::int, 600, '15 maart: nog 600 over deze week');
select is((household_balance('00000000-0000-0000-0000-0000000000b3', '2026-02-12 12:00+01')->>'spent_week')::int, 1000, 'donderdag 12 februari: 1.000 besteed deze week');
select is((household_balance('00000000-0000-0000-0000-0000000000b3', '2026-02-12 12:00+01')->>'week_left')::int, 0, '12 februari: meer dan het weekbudget gebruikt, deze week niets meer over');
select is((household_balance('00000000-0000-0000-0000-0000000000b3', '2026-02-12 12:00+01')->>'available')::int, 3200, '12 februari: 7 weken (4.200) - 1.000 = 3.200, het saldo blijft wel bruikbaar');
select is((household_balance('00000000-0000-0000-0000-0000000000b3', '2026-02-09 00:00+01')->>'spent_week')::int, 1000, 'maandag 9 februari 00:00: hoort bij dezelfde week');
select is((household_balance('00000000-0000-0000-0000-0000000000b3', '2026-02-08 23:59+01')->>'spent_week')::int, 0, 'zondag 8 februari 23:59: vorige week');
select is((household_balance('00000000-0000-0000-0000-0000000000b7', '2027-01-06 12:00+01')->>'accrued')::int, 600, 'nieuw jaar: alleen week 1 opgebouwd');
select is((household_balance('00000000-0000-0000-0000-0000000000b7', '2027-01-06 12:00+01')->>'spent_year')::int, 5, 'nieuw jaar: scans van vóór maandag 4 jan 00:00 (Amsterdam) tellen niet');
select is((household_balance('00000000-0000-0000-0000-0000000000b7', '2026-12-30 12:00+01')->>'spent_year')::int, 7, 'oud jaar: zondagavond 3 januari hoort nog bij 2026');

-- h4: startmaand november → opbouw vanaf de week met 1 november (maandag 26 oktober)
insert into households (id, name, start_month, budget_override) values
  ('00000000-0000-0000-0000-0000000000b4', 'Familie November', '2026-11-01', 31200);
select is((household_balance('00000000-0000-0000-0000-0000000000b4', '2026-11-20 12:00+01')->>'accrued')::int, 2400, 'start november: 4 weken opgebouwd op 20 november');
select is((household_balance('00000000-0000-0000-0000-0000000000b4', '2026-10-20 12:00+02')->>'available')::int, 0, 'voor de startweek: geen tegoed');
select is((household_balance('00000000-0000-0000-0000-0000000000b4', '2026-10-20 12:00+02')->>'can_advance')::boolean, false, 'voor de startweek: geen voorschot');
select is((household_balance('00000000-0000-0000-0000-0000000000b4', '2026-10-20 12:00+02')->>'week_allowance')::int, 0, 'voor de startweek: geen weektegoed');

-- h5: voorschot in de week van maandag 9 maart
insert into households (id, name, start_month, budget_override) values
  ('00000000-0000-0000-0000-0000000000b5', 'Familie Voorschot', '2026-01-01', 31200);
insert into advances (household_id, week, amount) values ('00000000-0000-0000-0000-0000000000b5', '2026-03-09', 600);
select is((household_balance('00000000-0000-0000-0000-0000000000b5', '2026-03-12 12:00+01')->>'available')::int, 7200, 'week met voorschot: 6.600 + 600');
select is((household_balance('00000000-0000-0000-0000-0000000000b5', '2026-03-12 12:00+01')->>'can_advance')::boolean, false, 'al een voorschot deze week');
select is((household_balance('00000000-0000-0000-0000-0000000000b5', '2026-03-12 12:00+01')->>'week_budget')::int, 1200, 'weekbudget 600 + voorschot 600');
select is((household_balance('00000000-0000-0000-0000-0000000000b5', '2026-03-19 12:00+01')->>'available')::int, 7200, 'week erna: het tegoed van deze week was al gebruikt');
select is((household_balance('00000000-0000-0000-0000-0000000000b5', '2026-03-19 12:00+01')->>'can_advance')::boolean, false, 'geen voorschot in de week na een voorschot');
select is((household_balance('00000000-0000-0000-0000-0000000000b5', '2026-03-19 12:00+01')->>'week_budget')::int, 0, 'week na het voorschot: weekbudget 0');
select is((household_balance('00000000-0000-0000-0000-0000000000b5', '2026-03-26 12:00+01')->>'can_advance')::boolean, true, 'twee weken later: voorschot kan weer');
select is((household_balance('00000000-0000-0000-0000-0000000000b5', '2026-03-26 12:00+01')->>'available')::int, 7800, 'twee weken later: 13 weken opgebouwd');

-- h6: voorschot in de laatste week van het jaar leent week 1 van het nieuwe jaar
insert into households (id, name, start_month, budget_override) values
  ('00000000-0000-0000-0000-0000000000b6', 'Familie Jaarwissel', '2026-01-01', 31200);
insert into advances (household_id, week, amount) values ('00000000-0000-0000-0000-0000000000b6', '2026-12-28', 600);
select is((household_balance('00000000-0000-0000-0000-0000000000b6', '2026-12-30 12:00+01')->>'available')::int, 32400, 'laatste week met voorschot: 53 weken (31.800) + 600');
select is((household_balance('00000000-0000-0000-0000-0000000000b6', '2027-01-06 12:00+01')->>'available')::int, 0, 'week 1 na het voorschot: 600 - 600 = 0');
select is((household_balance('00000000-0000-0000-0000-0000000000b6', '2027-01-06 12:00+01')->>'can_advance')::boolean, false, 'week 1 na het voorschot: geen nieuw voorschot');
select is((household_balance('00000000-0000-0000-0000-0000000000b6', '2027-01-13 12:00+01')->>'available')::int, 600, 'week 2: week 1 blijft verbruikt (600, niet 1.200)');
select is((household_balance('00000000-0000-0000-0000-0000000000b6', '2027-06-02 12:00+02')->>'available')::int, 12600, 'juni: 22 weken (13.200) - 600 = 12.600');

-- ---------------------------------------------------------------------------
-- Registreren als lid (authenticated)
-- ---------------------------------------------------------------------------
-- h2: krap budget: 52 per jaar = 1 per week. Wat sinds de startmaand is opgebouwd is
-- al opgemaakt op 1 punt na (in een eerdere week), zodat het saldo nu precies 1 is.
insert into households (id, name, start_month, budget_override, auth_user_id) values
  ('00000000-0000-0000-0000-0000000000b2', 'Familie Krap', date_trunc('month', now() at time zone 'Europe/Amsterdam')::date, 52, '00000000-0000-0000-0000-0000000000a2');
insert into visits (id, household_id, entrance_id, started_at, ended_at, status) values
  ('00000000-0000-0000-0000-0000000d0002', '00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-00000000e001', now() - interval '8 days', now() - interval '8 days', 'closed');
insert into scans (visit_id, household_id, product_id, points, quantity, created_at)
select '00000000-0000-0000-0000-0000000d0002', '00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-00000000f001',
       (household_balance('00000000-0000-0000-0000-0000000000b2')->>'available')::int - 1, 1,
       (date_trunc('week', now() at time zone 'Europe/Amsterdam') - interval '1 day') at time zone 'Europe/Amsterdam';
select is((household_balance('00000000-0000-0000-0000-0000000000b2')->>'available')::int, 1, 'krap huishouden: saldo 1');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);

select is(register_scan('T1')->>'error', 'NO_VISIT', 'zonder bezoek: eerst inchecken');

reset role;
select is((start_visit('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000e001')->>'already')::boolean, false, 'start_visit opent een bezoek');
select is((start_visit('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000e001')->>'already')::boolean, true, 'tweede keer inchecken: al binnen');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);

select is(register_scan('ONBEKEND')->>'error', 'UNKNOWN_PRODUCT', 'onbekende code');

create temp table before_scan as select (household_balance('00000000-0000-0000-0000-0000000000b1')->>'available')::int as v,
                                        (household_balance('00000000-0000-0000-0000-0000000000b1')->>'week_left')::int as w;
create temp table scan1 as select register_scan('t3') as r;
select is((select (r->>'ok')::boolean from scan1), true, 'scan lukt met kleine letters');
select is((select (r->'balance'->>'available')::int from scan1), (select v - 3 from before_scan), 'saldo daalt direct met 3 punten');
select is((select (r->'balance'->>'week_left')::int from scan1), (select w - 3 from before_scan), 'over deze week daalt ook met 3 punten');
select is((select r->'product'->>'name' from scan1), 'Test drie', 'resultaat bevat het product');
select is((select sum((c->>'spent_week')::int)::int from jsonb_array_elements(my_overview()->'categories') c), 3, 'overzicht: 3 punten deze week per categorie');

select is((register_scan('TMAX')->>'ok')::boolean, true, 'eerste van max-product lukt');
select is(register_scan('TMAX')->>'error', 'MAX_REACHED', 'tweede van max-product: maximum bereikt');

select is((remove_scan((select (r->>'scan_id')::uuid from scan1))->'balance'->>'available')::int, (select v - 1 from before_scan), 'terugleggen geeft de 3 punten terug');
select is(remove_scan('00000000-0000-0000-0000-000000000000')->>'error', 'NOT_FOUND', 'onbekende scan terugleggen');

-- krap huishouden
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
reset role;
select ok((start_visit('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-00000000e001')->>'ok')::boolean, 'krap huishouden checkt in');
set local role authenticated;

select is(register_scan('T3')->>'error', 'INSUFFICIENT', '3 punten met saldo 1: te weinig');
select is((register_scan('T3')->>'can_advance')::boolean, false, 'voorschot van 1 helpt niet bij 3 punten');
select is((register_scan('T2')->>'can_advance')::boolean, true, '2 punten: voorschot van volgende week helpt');
select is((register_scan('T2', true)->>'advance_used')::boolean, true, 'met voorschot lukt de scan');
select is((household_balance('00000000-0000-0000-0000-0000000000b2')->>'available')::int, 0, 'saldo precies op');
select is(register_scan('T1')->>'error', 'INSUFFICIENT', 'saldo op: volgende scan geweigerd');
select is((register_scan('T1', true)->>'ok')::boolean, false, 'tweede voorschot in dezelfde week kan niet');

-- afronden bij de kassa (de server roept dit aan als service role), daarna niet meer terugleggen
set local role service_role;
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
select is((finish_visit('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000e002')->>'ok')::boolean, true, 'uitchecken lukt');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select is(remove_scan((select id from scans where household_id = '00000000-0000-0000-0000-0000000000b1' and removed_at is null limit 1))->>'error', 'VISIT_CLOSED', 'na de kassa niet meer terugleggen');
select is(register_scan('T1')->>'error', 'NO_VISIT', 'na de kassa: geen open bezoek meer');

select * from finish();
rollback;
