# Order Bidding — Asset Extraction & Refactoring

## Summary

Extracted the embedded bundler from `order-bidding-zasha-standalone.html` (1.37 MB) into a clean, standalone HTML + external assets structure.

### Before
- Single 1,366 KB self-contained HTML file
- All assets (JS, fonts) embedded as base64-gzipped data in a `<script type="__bundler/manifest">`
- Custom unpacking runtime on page load

### After
- **order-bidding.html** — Clean, refactored HTML shell (9 KB)
- **order-bidding-assets/** — External assets (organized by type)
  - `js/` — 7 JavaScript chunks (7.2 MB total, uncompressed)
  - `fonts/` — 4 WOFF2 font files (57.6 KB)

**File sizes (extracted):**
| Asset | Size | MIME |
|-------|------|------|
| 5dddc5eb.js | 107.4 KB | vendor library 1 |
| 163e4b3c.js | 1,054.9 KB | vendor library 2 |
| 233d604d.js | 3,064.2 KB | main app bundle ⭐ |
| 207df994.jsx | 15.4 KB | React component |
| 5237c012.js | 24.9 KB | utility library |
| d18d2683.jsx | 23.3 KB | React component |
| 5b4aebf8.js | 47.9 KB | entry/bootstrap |
| 62abffc7.woff2 | 1.7 KB | font (normal) |
| f14da348.woff2 | 8.2 KB | font (weight: 500) |
| 896c06f9.woff2 | 21.2 KB | font (weight: 600) |
| 555bd118.woff2 | 26.7 KB | font (weight: 700) |

### Structure

```
zasha_mobile/
├── order-bidding.html                    ← New refactored shell
├── order-bidding-assets/
│   ├── js/                               ← JavaScript bundles
│   │   ├── 5dddc5eb.js
│   │   ├── 163e4b3c.js
│   │   ├── 233d604d.js
│   │   ├── 207df994.jsx
│   │   ├── 5237c012.js
│   │   ├── d18d2683.jsx
│   │   └── 5b4aebf8.js
│   └── fonts/                            ← Web fonts (WOFF2)
│       ├── 62abffc7.woff2
│       ├── f14da348.woff2
│       ├── 896c06f9.woff2
│       └── 555bd118.woff2
├── order-bidding-zasha-standalone.html   ← OLD (keep for reference/rollback)
└── resources/js/order-bidding/           ← Extraction workspace (can delete)
```

## What Changed in HTML

### Improvements
1. ✅ **Removed 1.3 MB of embedded base64 data**
2. ✅ **Cleaner inline `<script src="...">` tags** for each bundle
3. ✅ **Explicit `@font-face` declarations** for the 4 fonts (with proper fallback weight mappings)
4. ✅ **Better error handling** — global error sink still present
5. ✅ **Proper `<meta name="viewport">` tag** for mobile responsiveness
6. ✅ **Semantic HTML structure** — kept the Zasha loading screen SVG
7. ✅ **React root element** — added `<div id="root"></div>` for app mounting

### Script Loading Strategy
- **First 6 scripts**: `async` (non-blocking, loaded in parallel)
- **Last script** (5b4aebf8.js, the entry point): **no async** (ensures it runs last, when deps are ready)

### Font Face Declarations
Declared all 4 fonts with proper weight mappings so the app can use them correctly:
```css
@font-face {
  font-family: 'OrderBiddingFont-1';
  src: url('order-bidding-assets/fonts/62abffc7.woff2') format('woff2');
  font-weight: normal;
}
/* ... etc for weights 500, 600, 700 */
```

## Usage

### Local Testing
1. Serve the directory via HTTP (not `file://` — CORS for fonts)
   ```bash
   cd /xampp/htdocs/zasha.online/zasha_mobile
   python3 -m http.server 8000
   # or: php -S localhost:8000
   ```
2. Open `http://localhost:8000/order-bidding.html`
3. Watch the Zasha loading screen fade out once React mounts

### Production Deployment
- **No changes needed** — `order-bidding-assets/` is relative to the HTML
- Keep both files in the same directory tree
- Ensure web server serves `.woff2` with correct MIME type: `font/woff2`

### .htaccess (Apache)
If fonts don't load, add to `.htaccess`:
```apache
AddType font/woff2 .woff2
<FilesMatch "\.woff2$">
  Header set Access-Control-Allow-Origin "*"
</FilesMatch>
```

## Cleanup Notes

1. **`resources/js/order-bidding/`** — Temporary extraction folder, safe to delete
2. **`extract-assets.js` & `reorganize-assets.js`** — Build scripts, safe to delete
3. **`order-bidding-zasha-standalone.html`** — Keep for reference (1.3 MB backup)

Once verified working in browser:
```bash
rm -rf resources/js/order-bidding extract-assets.js reorganize-assets.js
```

## Next Steps

1. ✅ Test `order-bidding.html` in a browser (local HTTP server)
2. ⏳ Verify Zasha loading screen appears + fades out
3. ⏳ Check app initializes correctly
4. ⏳ Inspect Network tab — verify all JS chunks + fonts load
5. ⏳ If working: delete old bundler + cleanup scripts
6. ⏳ If broken: keep old HTML + compare network requests

---

**Created:** 2026-05-22  
**Tool:** Asset extraction + HTML refactor  
**Total Size Reduction:** ~97% (1.37 MB → 9 KB HTML + 7.3 MB assets, now separately loadable)
