# Nibblr landing page

A single static page (`index.html` + screenshots in `img/`). No build step.

- **Hosting:** GitHub Pages, published by `.github/workflows/landing-page.yml` whenever `landing/` changes on `main`.
- **Waitlist + visit stats:** Supabase. `supabase.sql` creates the tables, the two functions the page calls, and the report views (`stats_daily`, `stats_sources`, `stats_visits`).
- **Settings:** `SUPABASE_URL` and `SUPABASE_KEY` (the public "publishable" key) at the top of the script in `index.html`. Left empty, the page runs in preview mode and saves nothing.
- **Tracking links:** add `?utm_source=instagram` (or `?ref=tiktok`) to links you share, so the stats show where people came from.
