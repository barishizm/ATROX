# web/

The site at [atrox.online](https://atrox.online): plain HTML, CSS and JavaScript, no build step. Pages are in English and Turkish.

| Path | Contents |
|---|---|
| `index.html`, `home.css`, `home.js` | Home page |
| `privacy/`, `terms/`, `support/` | Legal and support pages, linked from the app; styled by `site.css` |
| `u/index.html` | Friend invites, `/u/<username>`. With the app installed iOS opens the app instead |
| `.well-known/apple-app-site-association` | Universal links for `/u/*` |
| `vercel.json` | Rewrites and security headers |
| `fonts/` | Archivo (SIL Open Font License) |

Third-party notices: [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md). The design system of the site is the [`DESIGN.md`](../DESIGN.md) in the
repository root.

## Preview

```bash
python3 -m http.server 8000 --directory web
```

The rewrites and headers of `vercel.json` apply only on Vercel, so open an invite locally at `/u/`.

## Deploying

Vercel serves this folder as it is and is connected to the repository, so a merge to `main` can publish the site.

- The domain must match `APP_LINK_HOST` in [`ios/Config/Base.xcconfig`](../ios/Config/Base.xcconfig). The addresses of the legal pages are set
  there too.
- `apple-app-site-association` must be served as JSON without a redirect.
- The security policy allows inline scripts by hash. After changing the script in `u/index.html`, update the hash in `vercel.json`;
  `python3 tools/test_web_csp.py` checks it, also in CI.
- When the data handling of the app changes, update `privacy/` in both languages and its date.
- With `cleanUrls` a rewrite has to name the page without `index.html` (`/u`); `/u/index.html` answers 404.
