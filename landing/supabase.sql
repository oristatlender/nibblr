-- Nibblr landing page: where waitlist emails and anonymous visit counts are stored.
-- Plain-English summary:
--   * waitlist  = one row per email that signed up.
--   * page_events = one row per thing that happened on the page (a visit, a visitor
--     who stuck around, a signup). No cookies, no names, no IP addresses.
--   * The public website can only ADD rows through two small functions. It can never
--     read the lists back, so nobody can scrape the emails.
--   * The "stats_*" views are ready-made reports you can open in the Supabase dashboard.

create table if not exists public.waitlist (
  id bigint generated always as identity primary key,
  email text not null unique check (email ~* '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$' and length(email) <= 254),
  created_at timestamptz not null default now(),
  session_id text,
  referrer text,
  utm_source text,
  utm_medium text,
  utm_campaign text,
  device text
);

create table if not exists public.page_events (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  type text not null check (type in ('view', 'engaged', 'signup')),
  session_id text not null check (length(session_id) <= 64),
  path text,
  referrer text,
  utm_source text,
  utm_medium text,
  utm_campaign text,
  device text
);
create index if not exists page_events_created_idx on public.page_events (created_at);
create index if not exists page_events_session_idx on public.page_events (session_id);

-- Lock both tables: no direct reading or writing from the website.
alter table public.waitlist enable row level security;
alter table public.page_events enable row level security;
revoke all on public.waitlist, public.page_events from anon, authenticated;

-- Function the page calls to count a visit / engagement.
create or replace function public.track_event(
  p_type text, p_session text, p_path text default '', p_referrer text default '',
  p_utm_source text default '', p_utm_medium text default '', p_utm_campaign text default '', p_device text default ''
) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_type not in ('view', 'engaged') then return; end if;
  -- one 'engaged' per visit, and ignore floods from a single visit
  if p_type = 'engaged' and exists (select 1 from public.page_events where session_id = p_session and type = 'engaged') then return; end if;
  if (select count(*) from public.page_events where session_id = p_session) > 50 then return; end if;
  insert into public.page_events (type, session_id, path, referrer, utm_source, utm_medium, utm_campaign, device)
  values (p_type, left(p_session, 64), left(p_path, 200), left(p_referrer, 200), left(p_utm_source, 100),
          left(p_utm_medium, 100), left(p_utm_campaign, 100), left(p_device, 20));
end $$;

-- Function the page calls when someone joins. A repeat email is quietly accepted
-- (so nobody can test whether an address is already on the list).
create or replace function public.join_waitlist(
  p_email text, p_session text default '', p_path text default '', p_referrer text default '',
  p_utm_source text default '', p_utm_medium text default '', p_utm_campaign text default '', p_device text default ''
) returns void
language plpgsql security definer set search_path = '' as $$
declare e text := lower(trim(p_email));
begin
  if e !~* '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$' or length(e) > 254 then
    raise exception 'invalid email';
  end if;
  insert into public.waitlist (email, session_id, referrer, utm_source, utm_medium, utm_campaign, device)
  values (e, left(p_session, 64), left(p_referrer, 200), left(p_utm_source, 100), left(p_utm_medium, 100), left(p_utm_campaign, 100), left(p_device, 20))
  on conflict (email) do nothing;
  if found then
    insert into public.page_events (type, session_id, path, referrer, utm_source, utm_medium, utm_campaign, device)
    values ('signup', left(coalesce(p_session, ''), 64), left(p_path, 200), left(p_referrer, 200), left(p_utm_source, 100),
            left(p_utm_medium, 100), left(p_utm_campaign, 100), left(p_device, 20));
  end if;
end $$;

revoke all on function public.track_event(text,text,text,text,text,text,text,text), public.join_waitlist(text,text,text,text,text,text,text,text) from public, anon, authenticated;
grant execute on function public.track_event(text,text,text,text,text,text,text,text), public.join_waitlist(text,text,text,text,text,text,text,text) to anon;

-- ---------- Ready-made reports (only visible to you in the dashboard) ----------

-- One row per visit (a browser tab session), with where it came from.
create or replace view public.stats_visits with (security_invoker = true) as
select session_id,
       min(created_at) as started_at,
       coalesce(nullif(max(utm_source), ''), nullif(max(referrer), ''), 'direct') as source,
       max(device) as device,
       bool_or(type = 'engaged') as engaged,
       bool_or(type = 'signup') as signed_up
from public.page_events group by session_id;

-- Daily totals: visits, bounces, signups and conversion rate.
create or replace view public.stats_daily with (security_invoker = true) as
select (started_at at time zone 'America/Chicago')::date as day,
       count(*) as visits,
       count(*) filter (where not engaged and not signed_up) as bounces,
       round(100.0 * count(*) filter (where not engaged and not signed_up) / nullif(count(*), 0), 1) as bounce_rate_pct,
       count(*) filter (where signed_up) as signups,
       round(100.0 * count(*) filter (where signed_up) / nullif(count(*), 0), 1) as conversion_pct
from public.stats_visits group by 1 order by 1 desc;

-- Where visitors come from, all time.
create or replace view public.stats_sources with (security_invoker = true) as
select source,
       count(*) as visits,
       round(100.0 * count(*) filter (where not engaged and not signed_up) / nullif(count(*), 0), 1) as bounce_rate_pct,
       count(*) filter (where signed_up) as signups,
       round(100.0 * count(*) filter (where signed_up) / nullif(count(*), 0), 1) as conversion_pct
from public.stats_visits group by source order by visits desc;

revoke all on public.stats_visits, public.stats_daily, public.stats_sources from anon, authenticated;
