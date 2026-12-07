# Nibblr landing page

A single static page (`index.html` + screenshots in `img/`). No build step.

- **Hosting:** GitHub Pages, published by `.github/workflows/landing-page.yml` whenever `landing/` changes on `main`.
- **Waitlist + visit stats:** Supabase. `../supabase/landing.sql` creates the tables, the two functions the page calls, and the report views (`stats_daily`, `stats_sources`, `stats_visits`).
- **Settings:** `SUPABASE_URL` and `SUPABASE_KEY` (public anon key) at the top of the script in `index.html` point at the Supabase project "nibblr". Empty both to run in preview mode.
- **Tracking links:** add `?utm_source=instagram` (or `?ref=tiktok`) to links you share, so the stats show where people came from.
