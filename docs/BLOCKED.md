# Needs the user

Items the autopilot run cannot finish alone. Work continued elsewhere.

| # | What | Why it is blocked | What to do |
|---|---|---|---|
| X1 | The staging project answers HTTP 404 for `catalog_versions` (seen in the app log of a Debug build, 2026-12-22 02:22). The app keeps its bundled catalog, so nothing breaks on screen. | Remote projects are off limits for this run. | Check in the Supabase dashboard whether the staging project is paused or its schema is missing. |
