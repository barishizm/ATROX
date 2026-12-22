# Needs the user

Items the autopilot run cannot finish alone. Work continued elsewhere.

| # | What | Why it is blocked | What to do |
|---|---|---|---|
| X1 | The staging project answers HTTP 404 for `catalog_versions` (seen in the app log of a Debug build, 2026-12-22 02:22). The app keeps its bundled catalog, so nothing breaks on screen. | Remote projects are off limits for this run. | Check in the Supabase dashboard whether the staging project is paused or its schema is missing. |
| X2 | Name DeepSeek on the coach's first consent screen instead of only under "Read the details". | You simplified that screen on 2026-12-15. App Review 5.1.2 wants the recipient named before data is sent; the details link may or may not be enough for a reviewer. | Decide: one line ("Sent to DeepSeek, a third-party AI service") would settle it. |
| X3 | A demo account for App Review (coach, food analysis, friends, Pro). | Creating accounts and anything in App Store Connect is yours. | Create it before submitting; the rest of the app needs none now. |
| X4 | The published privacy policy says the app does not use the camera or the microphone and does not mention food tracking at all. Both are wrong today. The draft in `web/privacy` is corrected. | Publishing is off limits, and a lawyer should read it. | Review the diff of `web/privacy/index.html`, set the date, publish. |
