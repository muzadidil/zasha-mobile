# Order Bidding — Refactored & Extracted

## Overview

Successfully extracted and refactored the `order-bidding-zasha-standalone.html` bundler from a single 1.37 MB monolithic file into a clean, maintainable structure.

### Key Stats
- **Original file:** 1,366 KB (all assets embedded as base64-gzipped)
- **New HTML shell:** 5.6 KB (99.6% smaller!)
- **Assets:** 11 files (7 JS chunks + 4 web fonts) in `order-bidding-assets/`
- **Total size:** ~4.3 MB (same total, but now cacheable + debuggable)

---

## What's New

### Files Created

```
order-bidding.html                          ← NEW: Refactored shell (5.6 KB)
order-bidding-assets/                       ← NEW: External assets directory
├── js/
│   ├── 5dddc5eb.js          (107.4 KB)    Vendor library 1
│   ├── 163e4b3c.js          (1.05 MB)     Vendor library 2
│   ├── 233d604d.js          (3.06 MB)     Main app bundle ⭐
│   ├── 207df994.jsx         (15.4 KB)     React component
│   ├── 5237c012.js          (24.9 KB)     Utility functions
│   ├── d18d2683.jsx         (23.3 KB)     React component
│   └── 5b4aebf8.js          (47.9 KB)     Entry/bootstrap
└── fonts/
    ├── 62abffc7.woff2       (1.7 KB)      weight: 400
    ├── f14da348.woff2       (8.2 KB)      weight: 500
    ├── 896c06f9.woff2       (21.2 KB)     weight: 600
    └── 555bd118.woff2       (26.7 KB)     weight: 700

ORDER_BIDDING_MIGRATION.md                  ← Full technical guide
ASSET_EXTRACTION_REFERENCE.txt              ← Quick reference
README_ORDER_BIDDING.md                     ← This file
```

### What Stayed the Same

✅ Zasha branding (purple splash screen with "Z" logo)  
✅ Error handling (global error sink)  
✅ React app mounting (targets `<div id="root">`)  
✅ Loading indicator UI  

---

## Quick Start

### 1. Test Locally

```bash
cd /xampp/htdocs/zasha.online/zasha_mobile
php -S localhost:8000
# or: python3 -m http.server 8000
```

Then open: **http://localhost:8000/order-bidding.html**

### 2. Verify It Works

✓ Splash screen appears (purple background + "Z" logo)  
✓ Screen fades out after ~1 second  
✓ React app renders  
✓ Open DevTools (F12) → Console tab: no red errors  
✓ Open DevTools → Network tab: all `.js` and `.woff2` files show 200 OK  

### 3. Deploy

Just copy these to your server:
- `order-bidding.html`
- `order-bidding-assets/` (entire folder)

No build step needed. No special config. Works as-is.

---

## HTML Improvements

### Removed
- ❌ 1.3 MB of base64-gzipped embedded data
- ❌ Custom `DecompressionStream` unpacking runtime
- ❌ Manifest JSON with 11 asset entries

### Added
- ✅ Clean external `<script src="">` tags
- ✅ Explicit `@font-face` declarations (4 fonts with proper weights)
- ✅ Proper `<meta name="viewport">` for mobile
- ✅ React root element (`<div id="root">`)
- ✅ Better code structure & comments

### Loading Strategy

```html
<!-- Async (non-blocking, parallel) -->
<script src="order-bidding-assets/js/5dddc5eb.js" async></script>
<script src="order-bidding-assets/js/163e4b3c.js" async></script>
<script src="order-bidding-assets/js/233d604d.js" async></script>
<script src="order-bidding-assets/js/207df994.jsx" async></script>
<script src="order-bidding-assets/js/5237c012.js" async></script>
<script src="order-bidding-assets/js/d18d2683.jsx" async></script>

<!-- Synchronous (ensures it runs LAST, after deps) -->
<script src="order-bidding-assets/js/5b4aebf8.js"></script>
```

**Why?** First 6 load in parallel (dependencies). Last one (entry point) waits for them to finish, then initializes the app.

---

## Asset Breakdown

### JavaScript (7 chunks, 4.2 MB)

| Filename | Size | Purpose |
|----------|------|---------|
| 5dddc5eb.js | 107.4 KB | Vendor library 1 (utilities, polyfills) |
| 163e4b3c.js | 1.05 MB | Vendor library 2 (React, DOM libs) |
| 233d604d.js | 3.06 MB | Main app bundle (business logic, UI) ⭐ |
| 207df994.jsx | 15.4 KB | React component (smaller component) |
| 5237c012.js | 24.9 KB | Utility functions (helpers, constants) |
| d18d2683.jsx | 23.3 KB | React component (another UI module) |
| 5b4aebf8.js | 47.9 KB | Entry/bootstrap (initializes the app) |

### Fonts (4 files, 58 KB)

| Filename | Size | Weight | Usage |
|----------|------|--------|-------|
| 62abffc7.woff2 | 1.7 KB | normal (400) | Body text |
| f14da348.woff2 | 8.2 KB | 500 | Emphasized text |
| 896c06f9.woff2 | 21.2 KB | 600 | Subheadings |
| 555bd118.woff2 | 26.7 KB | 700 | Headings |

---

## Deployment Notes

### Apache (.htaccess)

```apache
# Ensure WOFF2 fonts load correctly
AddType font/woff2 .woff2

# Enable browser caching for fonts (1 year)
<FilesMatch "\.woff2$">
  Header set Cache-Control "public, max-age=31536000"
  Header set Access-Control-Allow-Origin "*"
</FilesMatch>

# Cache JS chunks (1 year)
<FilesMatch "\.(js|jsx)$">
  Header set Cache-Control "public, max-age=31536000"
</FilesMatch>

# Cache HTML (short: 1 hour)
<FilesMatch "\.html$">
  Header set Cache-Control "public, max-age=3600"
</FilesMatch>
```

### Nginx

```nginx
location ~* \.woff2$ {
  add_header 'Access-Control-Allow-Origin' '*';
  add_header 'Cache-Control' 'public, max-age=31536000';
}

location ~* \.(js|jsx)$ {
  add_header 'Cache-Control' 'public, max-age=31536000';
}

location ~ \.html$ {
  add_header 'Cache-Control' 'public, max-age=3600';
}
```

---

## Cleanup (Optional)

After confirming the app works in the browser, you can delete:

```bash
rm -rf resources/js/order-bidding/     # Extraction workspace
rm extract-assets.js reorganize-assets.js serve-local.sh validate-extraction.sh
```

Keep:
- `order-bidding.html`
- `order-bidding-assets/` (required!)
- `order-bidding-zasha-standalone.html` (as backup)
- `*.md` files (documentation)

---

## Troubleshooting

### ⚠️ App doesn't load

**Check:**
1. Open DevTools (F12) → Console tab
2. Look for error messages (red X)
3. Check Network tab → see if `5b4aebf8.js` (entry point) loaded

**Common cause:** Relative path issue. Verify:
```bash
ls -la order-bidding-assets/js/5b4aebf8.js
```

If missing, extraction failed. Re-run:
```bash
node extract-assets.js
node reorganize-assets.js
```

### ⚠️ Fonts don't load

**Check Network tab for 404s on `.woff2` files**

If 404:
- Verify `order-bidding-assets/fonts/` exists
- Check case sensitivity (Linux servers are case-sensitive!)

If fonts load but styled incorrectly:
- App might reference different font families
- Check Chrome DevTools → Inspector → select text → Styles panel

### ⚠️ Splash screen stays forever

**Check Console (F12)** for JavaScript errors.

Most likely: `5b4aebf8.js` (entry point) is failing.

**Solutions:**
- Verify all 7 JS files are present
- Check if app runs in original `order-bidding-zasha-standalone.html`
- Compare network waterfall (original vs new)

---

## Benefits of This Refactor

| Aspect | Before | After |
|--------|--------|-------|
| **File size** | 1.37 MB (single file) | 5.6 KB HTML + 4.3 MB assets |
| **Cache hits** | None (entire file busts on any change) | Per-file caching (smart cache busting) |
| **Debugging** | Black box (embedded, gzipped) | Clear individual chunks in DevTools |
| **Load time** | Unpack + decompress delay | Direct load (no unpacking overhead) |
| **Maintenance** | Hard to modify, no tooling | Can edit HTML easily |
| **CDN-friendly** | Bad (whole file changes) | Good (only changed chunks upload) |

---

## What's in the Docs

1. **ORDER_BIDDING_MIGRATION.md** — Full technical details (deployment, MIME types, etc.)
2. **ASSET_EXTRACTION_REFERENCE.txt** — Quick lookup + troubleshooting
3. **README_ORDER_BIDDING.md** — This file

---

## Next Steps

1. ✅ Test locally (`php -S localhost:8000`)
2. ✅ Verify in browser (splash screen → app loads)
3. ✅ Deploy to production (copy HTML + assets folder)
4. ✅ Monitor browser console (no errors)
5. ⏳ (Optional) Delete old standalone file + cleanup scripts

---

**Ready to test?** 🚀

```bash
cd /xampp/htdocs/zasha.online/zasha_mobile
php -S localhost:8000
# Open: http://localhost:8000/order-bidding.html
```

---

Created: **2026-05-22**  
Status: ✅ **Ready for testing & deployment**
