#!/bin/bash
set -e

echo "🔍 Validating Order Bidding extraction..."
echo ""

ERRORS=0

# Check main HTML exists
if [ -f "order-bidding.html" ]; then
  echo "✅ order-bidding.html exists ($(wc -c < order-bidding.html | awk '{printf "%.1f KB", $1/1024}'))"
else
  echo "❌ order-bidding.html NOT FOUND"
  ((ERRORS++))
fi

# Check assets directory
if [ -d "order-bidding-assets" ]; then
  echo "✅ order-bidding-assets/ directory exists"
else
  echo "❌ order-bidding-assets/ directory NOT FOUND"
  ((ERRORS++))
fi

# Check JS files
JS_COUNT=$(find order-bidding-assets/js -type f 2>/dev/null | wc -l)
if [ "$JS_COUNT" = "7" ]; then
  echo "✅ JavaScript chunks (7 files):"
  find order-bidding-assets/js -type f -exec ls -lh {} \; | awk '{print "   • " $9 " (" $5 ")"}' | sort
else
  echo "❌ JavaScript chunks: expected 7, found $JS_COUNT"
  ((ERRORS++))
fi

# Check font files
FONT_COUNT=$(find order-bidding-assets/fonts -type f 2>/dev/null | wc -l)
if [ "$FONT_COUNT" = "4" ]; then
  echo "✅ Font files (4 WOFF2):"
  find order-bidding-assets/fonts -type f -exec ls -lh {} \; | awk '{print "   • " $9 " (" $5 ")"}' | sort
else
  echo "❌ Font files: expected 4, found $FONT_COUNT"
  ((ERRORS++))
fi

# Check documentation
if [ -f "ORDER_BIDDING_MIGRATION.md" ]; then
  echo "✅ ORDER_BIDDING_MIGRATION.md exists"
else
  echo "❌ ORDER_BIDDING_MIGRATION.md NOT FOUND"
  ((ERRORS++))
fi

if [ -f "ASSET_EXTRACTION_REFERENCE.txt" ]; then
  echo "✅ ASSET_EXTRACTION_REFERENCE.txt exists"
else
  echo "❌ ASSET_EXTRACTION_REFERENCE.txt NOT FOUND"
  ((ERRORS++))
fi

# Check HTML contains correct script tags
SCRIPT_COUNT=$(grep -c '<script src="order-bidding-assets' order-bidding.html 2>/dev/null || echo "0")
if [ "$SCRIPT_COUNT" = "7" ]; then
  echo "✅ HTML script tags (7 references to order-bidding-assets/)"
else
  echo "❌ HTML script tags: expected 7, found $SCRIPT_COUNT"
  ((ERRORS++))
fi

# Check for font-face declarations
FONTFACE_COUNT=$(grep -c '@font-face' order-bidding.html 2>/dev/null || echo "0")
if [ "$FONTFACE_COUNT" = "4" ]; then
  echo "✅ CSS @font-face declarations (4)"
else
  echo "❌ CSS @font-face declarations: expected 4, found $FONTFACE_COUNT"
  ((ERRORS++))
fi

echo ""
if [ $ERRORS -eq 0 ]; then
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo "✅ ALL CHECKS PASSED! Ready to test."
  echo ""
  echo "Next: php -S localhost:8000"
  echo "Then: Open http://localhost:8000/order-bidding.html"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  exit 0
else
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo "❌ $ERRORS ERROR(S) FOUND. Please check above."
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  exit 1
fi
