<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Order Bidding — zasha-app</title>
  <style>
    * { margin: 0; padding: 0; box-sizing: border-box; }
    body { background: #1F2F65; display: flex; align-items: center; justify-content: center; min-height: 100vh; font-family: -apple-system, BlinkMacSystemFont, sans-serif; }
    #__bundler_loading { position: fixed; bottom: 20px; right: 20px; font: 13px/1.4 -apple-system, BlinkMacSystemFont, sans-serif; color: #666; background: #fff; padding: 8px 14px; border-radius: 8px; box-shadow: 0 1px 4px rgba(0,0,0,0.12); z-index: 10000; }
    #__bundler_thumbnail { position: fixed; inset: 0; width: 100%; height: 100%; display: flex; align-items: center; justify-content: center; background: #1F2F65; z-index: 9999; }
    #__bundler_thumbnail svg { width: 100%; height: 100%; object-fit: contain; }
    #__bundler_placeholder { color: #999; font-size: 14px; }
  </style>
  <noscript>
    <style>#__bundler_loading { display: none; }</style>
    <div style="position:fixed;bottom:12px;left:12px;font:13px/1.4 -apple-system,BlinkMacSystemFont,sans-serif;color:#999;background:rgba(255,255,255,0.9);padding:6px 12px;border-radius:6px;box-shadow:0 1px 4px rgba(0,0,0,0.08);z-index:10000;">
      This page requires JavaScript to display.
    </div>
  </noscript>
</head>
<body>
  <div id="__bundler_thumbnail">
    <svg viewBox="0 0 1200 800" xmlns="http://www.w3.org/2000/svg">
      <rect width="1200" height="800" fill="#1F2F65"></rect>
      <!-- radar pulse rings -->
      <g transform="translate(600 400)" fill="none" stroke="#C9A227" stroke-width="6" opacity="0.55">
        <circle r="80"></circle>
        <circle r="140" opacity="0.4"></circle>
        <circle r="200" opacity="0.25"></circle>
      </g>
      <!-- center coin -->
      <circle cx="600" cy="400" r="62" fill="#C9A227"></circle>
      <text x="600" y="424" text-anchor="middle" font-family="system-ui, -apple-system, sans-serif" font-size="64" font-weight="800" fill="#172548">Z</text>
      <!-- caption -->
      <text x="600" y="600" text-anchor="middle" font-family="system-ui, -apple-system, sans-serif" font-size="34" font-weight="700" fill="#FFFFFF" opacity="0.9">Order Bidding</text>
      <text x="600" y="640" text-anchor="middle" font-family="system-ui, -apple-system, sans-serif" font-size="20" font-weight="500" fill="#FFFFFF" opacity="0.55">zasha-app · model inDrive</text>
    </svg>
  </div>
  <div id="__bundler_loading">Unpacking...</div>

  @vite(['resources/js/order-bidding.js'])
</body>
</html>
